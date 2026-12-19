# Despliegue de FastAPI en Azure con Docker y Azure CLI

Hecho por JuanCarlos61300

Este proyecto coge una API sencilla hecha con FastAPI (`app.py`), la mete en un contenedor Docker y automatiza con tres scripts de bash todo el camino hasta Azure: construir y versionar la imagen, subirla a Azure Container Registry (ACR) y desplegarla en una Azure Web App. Todo por línea de comandos, sin tocar el portal.

## Qué hay en el proyecto
```
├── app.py               # La API (rutas / y /health)
├── requirements.txt     # fastapi y uvicorn
├── Dockerfile           # Imagen python:3.12-slim, puerto 8000, uvicorn
├── build-image.sh       # Construye la imagen y la etiqueta con versión y latest
├── push-to-acr.sh       # Crea el ACR (si falta), hace login, re-etiqueta y sube las dos tags
├── deploy-webapp.sh     # Crea plan + Web App, configura imagen, puerto 8000 y CORS, y da la URL
└── .dockerignore
```

## Antes de empezar
Necesitas Docker, la Azure CLI y una cuenta de Azure activa (Azure for Students sirve):
```bash
docker --version
az --version
az login
az account show
chmod +x build-image.sh push-to-acr.sh deploy-webapp.sh
```

## Paso 1: construir la imagen y probarla en local
```bash
./build-image.sh              # versión 1.0.0 por defecto
./build-image.sh 1.1.0        # para otra versión, la pasas como argumento
docker run --rm -p 8000:8000 juan-fastapi-app:1.0.0
```
Abre http://localhost:8000 y http://localhost:8000/health para comprobar que funciona. El script crea siempre dos etiquetas: la de la versión (`1.0.0`) y `latest`. Si el build no consigue descargar las dependencias (problemas de DNS dentro de Docker), prueba con `BUILD_NETWORK=host ./build-image.sh`.

## Paso 2: subir la imagen a ACR
```bash
./push-to-acr.sh
```
Crea el resource group y el registro si no existen, hace login, re-etiqueta la imagen para el registro, sube las dos tags y al final te enseña las imágenes que hay en el ACR.

## Paso 3: desplegar la Web App
```bash
./deploy-webapp.sh
```
Crea el App Service Plan Linux, la Web App con la imagen del ACR, configura `WEBSITES_PORT=8000`, habilita CORS para cualquier origen y te enseña la URL final. El primer arranque tarda un par de minutos.

## Cambiar nombres o versión
Todas las variables están al principio de cada script y se pueden sobreescribir sin editar nada:
```bash
VERSION=1.1.0 ./push-to-acr.sh
ACR_NAME=otronombre LOCATION=francecentral ./push-to-acr.sh
SKU=F1 ./deploy-webapp.sh
```
Los nombres del ACR y de la Web App tienen que ser únicos en todo Azure. Si te dicen que ya están cogidos, cámbialos con las variables `ACR_NAME` y `WEBAPP_NAME`.

## Al terminar
Para no gastar crédito, borra todo de golpe:
```bash
az group delete --name juan-fastapi-rg --yes --no-wait
```
