#!/usr/bin/env bash
# Sube la cuenta de servicio de Firebase al servidor y activa las notificaciones push. Se corre DESDE LA MAC:
#   ./backend/scripts/subir-firebase.sh ~/Downloads/ciudadano-vigilante-6f4e8-xxxx.json
# Nunca muestra la llave privada: sólo revisa que el archivo sea la cuenta de servicio del proyecto correcto.
set -euo pipefail
HOST="${DEPLOY_HOST:-root@82.180.139.70}"
DIR=/opt/dronepolice
PROYECTO="${FIREBASE_PROJECT:-ciudadano-vigilante-6f4e8}"
ARCHIVO="${1:-}"
[ -f "$ARCHIVO" ] || { echo "Uso: $0 ruta/al/archivo.json (la clave que bajaste de Firebase)"; exit 1; }

# Validación sin imprimir secretos.
python3 - "$ARCHIVO" "$PROYECTO" <<'PY'
import json, sys
ruta, esperado = sys.argv[1], sys.argv[2]
try:
    d = json.load(open(ruta))
except Exception:
    sys.exit("El archivo no es un JSON válido.")
if d.get("type") != "service_account" or "private_key" not in d:
    sys.exit("Ese JSON no es una cuenta de servicio (falta type=service_account o private_key).")
if d.get("project_id") != esperado:
    sys.exit(f"La cuenta es del proyecto «{d.get('project_id')}», no de «{esperado}».")
print(f"Cuenta de servicio de {d['project_id']}: {d.get('client_email', '?')}")
PY

echo "→ Subiendo a $HOST:$DIR/secrets/firebase.json"
# La API corre como el usuario 1000 (node) dentro del contenedor: carpeta y archivo son suyos, 700/600.
ssh "$HOST" "mkdir -p $DIR/secrets && chown 1000:1000 $DIR/secrets && chmod 700 $DIR/secrets"
scp -q "$ARCHIVO" "$HOST:$DIR/secrets/firebase.json"
ssh "$HOST" "chown 1000:1000 $DIR/secrets/firebase.json && chmod 600 $DIR/secrets/firebase.json
  cd $DIR && docker compose up -d --force-recreate api >/dev/null 2>&1
  for i in \$(seq 1 30); do r=\$(curl -fsS http://127.0.0.1:6020/dronpolice-core/health 2>/dev/null) && { echo \"  salud: \$r\"; break; }; sleep 2; done
  docker compose logs --tail 20 api | grep -E '\[push\]' | tail -1"

read -r -p "¿Borrar la copia local ($ARCHIVO)? [s/N] " r
if [[ "$r" =~ ^[sS]$ ]]; then rm -f "$ARCHIVO" && echo "Copia local borrada."; fi
