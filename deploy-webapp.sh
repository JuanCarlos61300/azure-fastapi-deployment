#!/usr/bin/env bash
# Despliega una Azure Web App (contenedor Linux) con la imagen que está en el ACR.
#
# Uso:  ./deploy-webapp.sh
#       VERSION=1.1.0 ./deploy-webapp.sh      (despliega otra versión)
# Todas las variables se pueden sobreescribir desde fuera.
set -euo pipefail

# ── Variables reutilizables ────────────────────────────────────────────────
VERSION="${VERSION:-1.0.0}"
IMAGE_NAME="${IMAGE_NAME:-juan-fastapi-app}"
ACR_NAME="${ACR_NAME:-juancarlos61300acr}"
RESOURCE_GROUP="${RESOURCE_GROUP:-juan-fastapi-rg}"
LOCATION="${LOCATION:-westeurope}"
PLAN_NAME="${PLAN_NAME:-juan-fastapi-plan}"
WEBAPP_NAME="${WEBAPP_NAME:-juancarlos61300-fastapi}"   # globalmente único (forma parte de la URL)
SKU="${SKU:-B1}"                                        # B1 (de pago por uso) o F1 (gratis, con limitaciones)
APP_PORT="${APP_PORT:-8000}"

# ── Comprobaciones previas ─────────────────────────────────────────────────
command -v az >/dev/null 2>&1 || { echo "ERROR: falta 'az' (Azure CLI) en el PATH." >&2; exit 1; }
if ! az account show >/dev/null 2>&1; then
  echo "ERROR: no hay sesión en Azure. Ejecuta primero: az login" >&2
  exit 1
fi
if ! az acr show --name "${ACR_NAME}" >/dev/null 2>&1; then
  echo "ERROR: no existe el registro '${ACR_NAME}'. Ejecuta antes ./push-to-acr.sh" >&2
  exit 1
fi

if [ "$(az provider show --namespace Microsoft.Web --query registrationState -o tsv 2>/dev/null)" != "Registered" ]; then
  echo "==> Registrando el proveedor Microsoft.Web (puede tardar un minuto)..."
  az provider register --namespace Microsoft.Web --wait
fi

# ── 1. Resource group ──────────────────────────────────────────────────────
echo "==> [1/7] Resource group '${RESOURCE_GROUP}' en ${LOCATION}"
az group create --name "${RESOURCE_GROUP}" --location "${LOCATION}" --output none

# ── 2. App Service Plan Linux ──────────────────────────────────────────────
echo "==> [2/7] App Service Plan '${PLAN_NAME}' (${SKU}, Linux)"
if az appservice plan show --name "${PLAN_NAME}" --resource-group "${RESOURCE_GROUP}" >/dev/null 2>&1; then
  echo "    Ya existe, no se vuelve a crear."
else
  az appservice plan create --name "${PLAN_NAME}" --resource-group "${RESOURCE_GROUP}" \
    --location "${LOCATION}" --is-linux --sku "${SKU}" --output none
fi

# ── 3. Credenciales de administrador del ACR ──────────────────────────────
echo "==> [3/7] Credenciales del registro ${ACR_NAME}"
az acr update --name "${ACR_NAME}" --admin-enabled true --output none
ACR_LOGIN_SERVER="$(az acr show --name "${ACR_NAME}" --query loginServer -o tsv)"
ACR_USER="$(az acr credential show --name "${ACR_NAME}" --query username -o tsv)"
ACR_PASSWORD="$(az acr credential show --name "${ACR_NAME}" --query 'passwords[0].value' -o tsv)"
IMAGE="${ACR_LOGIN_SERVER}/${IMAGE_NAME}:${VERSION}"

# ── 4. Web App basada en contenedor ────────────────────────────────────────
echo "==> [4/7] Web App '${WEBAPP_NAME}'"
if az webapp show --name "${WEBAPP_NAME}" --resource-group "${RESOURCE_GROUP}" >/dev/null 2>&1; then
  echo "    Ya existe, solo se actualiza su configuración."
else
  az webapp create --name "${WEBAPP_NAME}" --resource-group "${RESOURCE_GROUP}" \
    --plan "${PLAN_NAME}" --container-image-name "${IMAGE}" --output none
fi

# ── 5. Imagen del ACR y credenciales ───────────────────────────────────────
echo "==> [5/7] Configurando la imagen ${IMAGE}"
az webapp config container set --name "${WEBAPP_NAME}" --resource-group "${RESOURCE_GROUP}" \
  --container-image-name "${IMAGE}" \
  --container-registry-url "https://${ACR_LOGIN_SERVER}" \
  --container-registry-user "${ACR_USER}" \
  --container-registry-password "${ACR_PASSWORD}" --output none

# ── 6. Puerto, CORS y logs ─────────────────────────────────────────────────
echo "==> [6/7] Puerto ${APP_PORT} (WEBSITES_PORT), CORS para cualquier origen y logs"
az webapp config appsettings set --name "${WEBAPP_NAME}" --resource-group "${RESOURCE_GROUP}" \
  --settings WEBSITES_PORT="${APP_PORT}" --output none
az webapp cors add --name "${WEBAPP_NAME}" --resource-group "${RESOURCE_GROUP}" \
  --allowed-origins '*' --output none
az webapp log config --name "${WEBAPP_NAME}" --resource-group "${RESOURCE_GROUP}" \
  --docker-container-logging filesystem --output none
az webapp restart --name "${WEBAPP_NAME}" --resource-group "${RESOURCE_GROUP}"

# ── 7. URL final y comprobación ────────────────────────────────────────────
HOST="$(az webapp show --name "${WEBAPP_NAME}" --resource-group "${RESOURCE_GROUP}" --query defaultHostName -o tsv)"
URL="https://${HOST}"
echo "==> [7/7] Esperando a que la aplicación responda (el primer arranque tarda un par de minutos)..."
for intento in $(seq 1 20); do
  if curl -fsS --max-time 10 "${URL}/health" >/dev/null 2>&1; then
    echo "    La aplicación responde."
    break
  fi
  echo "    intento ${intento}/20: todavía arrancando..."
  sleep 15
done

echo
echo "URL de la aplicación: ${URL}"
echo "Comprobación:         ${URL}/health"
echo "Ver logs:             az webapp log tail --name ${WEBAPP_NAME} --resource-group ${RESOURCE_GROUP}"
echo "Para no gastar crédito, borra todo al terminar: az group delete --name ${RESOURCE_GROUP} --yes --no-wait"
