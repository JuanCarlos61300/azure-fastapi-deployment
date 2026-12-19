#!/usr/bin/env bash
# Sube la imagen local a Azure Container Registry (ACR), creándolo si no existe.
#
# Uso:  ./push-to-acr.sh
#       VERSION=1.1.0 ./push-to-acr.sh
# Todas las variables se pueden sobreescribir desde fuera, por ejemplo:
#       ACR_NAME=otroregistro LOCATION=francecentral ./push-to-acr.sh
set -euo pipefail

# ── Variables reutilizables ────────────────────────────────────────────────
VERSION="${VERSION:-1.0.0}"
IMAGE_NAME="${IMAGE_NAME:-juan-fastapi-app}"
ACR_NAME="${ACR_NAME:-juancarlos61300acr}"        # globalmente único; solo minúsculas y números
RESOURCE_GROUP="${RESOURCE_GROUP:-juan-fastapi-rg}"
LOCATION="${LOCATION:-westeurope}"

# ── Comprobaciones previas ─────────────────────────────────────────────────
for herramienta in az docker; do
  command -v "${herramienta}" >/dev/null 2>&1 || { echo "ERROR: falta '${herramienta}' en el PATH." >&2; exit 1; }
done

if ! az account show >/dev/null 2>&1; then
  echo "ERROR: no hay sesión en Azure. Ejecuta primero: az login" >&2
  exit 1
fi

if ! docker image inspect "${IMAGE_NAME}:${VERSION}" >/dev/null 2>&1; then
  echo "ERROR: no existe la imagen local ${IMAGE_NAME}:${VERSION}. Constrúyela antes con ./build-image.sh ${VERSION}" >&2
  exit 1
fi

# Una suscripción nueva necesita tener registrado el proveedor de ACR
if [ "$(az provider show --namespace Microsoft.ContainerRegistry --query registrationState -o tsv 2>/dev/null)" != "Registered" ]; then
  echo "==> Registrando el proveedor Microsoft.ContainerRegistry (puede tardar un minuto)..."
  az provider register --namespace Microsoft.ContainerRegistry --wait
fi

# ── 1. Resource group (az group create es idempotente) ────────────────────
echo "==> [1/6] Resource group '${RESOURCE_GROUP}' en ${LOCATION}"
az group create --name "${RESOURCE_GROUP}" --location "${LOCATION}" --output none

# ── 2. ACR: se crea solo si no existe ──────────────────────────────────────
echo "==> [2/6] Azure Container Registry '${ACR_NAME}'"
if az acr show --name "${ACR_NAME}" --resource-group "${RESOURCE_GROUP}" >/dev/null 2>&1; then
  echo "    Ya existe, no se vuelve a crear."
  az acr update --name "${ACR_NAME}" --admin-enabled true --output none
else
  if [ "$(az acr check-name --name "${ACR_NAME}" --query nameAvailable -o tsv)" != "true" ]; then
    echo "ERROR: el nombre '${ACR_NAME}' no está disponible (los nombres de ACR son únicos en todo Azure)." >&2
    echo "       Elige otro: ACR_NAME=minombreunico ./push-to-acr.sh" >&2
    exit 1
  fi
  az acr create --name "${ACR_NAME}" --resource-group "${RESOURCE_GROUP}" \
    --location "${LOCATION}" --sku Basic --admin-enabled true --output none
  echo "    Creado."
fi

# ── 3. Login en el registro ────────────────────────────────────────────────
echo "==> [3/6] Login en ${ACR_NAME}"
az acr login --name "${ACR_NAME}"
ACR_LOGIN_SERVER="$(az acr show --name "${ACR_NAME}" --query loginServer -o tsv)"

# ── 4. Re-tag de la imagen local para el registro ──────────────────────────
echo "==> [4/6] Re-etiquetando para ${ACR_LOGIN_SERVER}"
docker tag "${IMAGE_NAME}:${VERSION}" "${ACR_LOGIN_SERVER}/${IMAGE_NAME}:${VERSION}"
docker tag "${IMAGE_NAME}:${VERSION}" "${ACR_LOGIN_SERVER}/${IMAGE_NAME}:latest"

# ── 5. Push de ambas tags ──────────────────────────────────────────────────
echo "==> [5/6] Subiendo ${IMAGE_NAME}:${VERSION} y ${IMAGE_NAME}:latest"
docker push "${ACR_LOGIN_SERVER}/${IMAGE_NAME}:${VERSION}"
docker push "${ACR_LOGIN_SERVER}/${IMAGE_NAME}:latest"

# ── 6. Verificación ────────────────────────────────────────────────────────
echo "==> [6/6] Repositorios en ${ACR_NAME}:"
az acr repository list --name "${ACR_NAME}" --output table
echo "Tags de ${IMAGE_NAME}:"
az acr repository show-tags --name "${ACR_NAME}" --repository "${IMAGE_NAME}" --output table

echo
echo "Listo. Imagen publicada en ${ACR_LOGIN_SERVER}/${IMAGE_NAME}:${VERSION}"
echo "Siguiente paso: ./deploy-webapp.sh"
