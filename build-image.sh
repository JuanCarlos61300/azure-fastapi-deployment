#!/usr/bin/env bash
# Construye la imagen Docker y la etiqueta con la versión y con latest.
#
# Uso:  ./build-image.sh            (usa la versión por defecto)
#       ./build-image.sh 1.1.0      (cambia la versión para un nuevo build)
set -euo pipefail

# ── Variables reutilizables (versionamiento semántico MAYOR.MENOR.PARCHE) ──
VERSION="${1:-${VERSION:-1.0.0}}"
IMAGE_NAME="${IMAGE_NAME:-juan-fastapi-app}"
BUILD_NETWORK="${BUILD_NETWORK:-}"   # opcional: BUILD_NETWORK=host si el build no resuelve DNS en tu máquina

if ! [[ "${VERSION}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "ERROR: la versión '${VERSION}' no es semántica. Usa el formato MAYOR.MENOR.PARCHE, por ejemplo 1.0.0" >&2
  exit 1
fi

if ! command -v docker >/dev/null 2>&1; then
  echo "ERROR: Docker no está instalado o no está en el PATH." >&2
  exit 1
fi

echo "==> [1/3] Construyendo la imagen ${IMAGE_NAME}:${VERSION}"
docker build ${BUILD_NETWORK:+--network "${BUILD_NETWORK}"} -t "${IMAGE_NAME}:${VERSION}" .

echo "==> [2/3] Etiquetando ${IMAGE_NAME}:${VERSION} también como ${IMAGE_NAME}:latest"
docker tag "${IMAGE_NAME}:${VERSION}" "${IMAGE_NAME}:latest"

echo "==> [3/3] Imágenes locales de ${IMAGE_NAME}:"
docker images "${IMAGE_NAME}"

echo
echo "Listo. Pruébala en local con:"
echo "  docker run --rm -p 8000:8000 ${IMAGE_NAME}:${VERSION}"
echo "Y para subirla a Azure: VERSION=${VERSION} ./push-to-acr.sh"
