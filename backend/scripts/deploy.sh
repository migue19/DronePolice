#!/usr/bin/env bash
# Despliega el backend desde la Mac al VPS compartido (/opt/dronepolice, Compose `dronepolice`).
# Respalda la base si ya existe, sube el código, construye con etiqueta del commit y reinicia sólo la API.
# La primera vez crea .env con una contraseña aleatoria que nunca sale del servidor.
set -euo pipefail
cd "$(dirname "$0")/.."
HOST="${DEPLOY_HOST:-root@82.180.139.70}"
DIR=/opt/dronepolice
VERSION="$(date -u +%Y%m%d%H%M)-$(git rev-parse --short HEAD 2>/dev/null || echo local)"

echo "→ Desplegando dronepolice-api:$VERSION en $HOST:$DIR"
ssh "$HOST" "mkdir -p $DIR/secrets && chmod 700 $DIR/secrets && \
  if docker compose -f $DIR/compose.yaml ps --status running db 2>/dev/null | grep -q db; then $DIR/scripts/backup-db.sh; fi"

COPYFILE_DISABLE=1 tar -c --no-xattrs --exclude node_modules --exclude .env --exclude secrets --exclude test . | ssh "$HOST" "tar -x -C $DIR"

ssh "$HOST" "cd $DIR && \
  if [ ! -f .env ]; then umask 077; { echo \"POSTGRES_PASSWORD=\$(openssl rand -hex 24)\"; grep -v '^POSTGRES_PASSWORD' .env.example | grep -v '^#'; } > .env; echo '  .env creado'; fi && \
  sed -i '/^API_VERSION=/d' .env && echo 'API_VERSION=$VERSION' >> .env && \
  echo '$VERSION' > VERSION && \
  docker compose build -q api && docker compose up -d && \
  for i in \$(seq 1 30); do curl -fsS http://127.0.0.1:6020/dronpolice-core/health && echo && exit 0; sleep 2; done; \
  docker compose logs --tail 50 api; exit 1"
