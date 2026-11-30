#!/usr/bin/env bash
# Sube la llave de Sign in with Apple al servidor, para revocar el acceso de Apple cuando alguien borra su cuenta.
# Se corre DESDE LA MAC:
#   ./backend/scripts/subir-apple.sh ~/Downloads/AuthKey_ABC123DEFG.p8
# El Key ID se toma del nombre del archivo (Apple lo nombra AuthKey_<KEY_ID>.p8) o del segundo argumento.
# Nunca muestra la llave: sólo revisa que sea una llave privada EC.
set -euo pipefail
HOST="${DEPLOY_HOST:-root@82.180.139.70}"
DIR=/opt/dronepolice
ARCHIVO="${1:-}"
[ -f "$ARCHIVO" ] || { echo "Uso: $0 ruta/AuthKey_XXXXXXXXXX.p8 [KEY_ID]"; exit 1; }
KEY_ID="${2:-$(basename "$ARCHIVO" | sed -nE 's/^AuthKey_([A-Z0-9]{10})\.p8$/\1/p')}"
[[ "$KEY_ID" =~ ^[A-Z0-9]{10}$ ]] || { echo "No pude sacar el Key ID del nombre del archivo; pásalo como segundo argumento."; exit 1; }

openssl pkey -in "$ARCHIVO" -noout 2>/dev/null || { echo "El archivo no es una llave privada válida."; exit 1; }
openssl pkey -in "$ARCHIVO" -text -noout 2>/dev/null | grep -q "prime256v1\|P-256" \
  || { echo "La llave no es EC P-256; ¿seguro que es la de Sign in with Apple?"; exit 1; }
echo "Llave de Sign in with Apple, Key ID $KEY_ID"

echo "→ Subiendo a $HOST:$DIR/secrets/apple-signin.p8"
ssh "$HOST" "mkdir -p $DIR/secrets && chown 1000:1000 $DIR/secrets && chmod 700 $DIR/secrets"
scp -q "$ARCHIVO" "$HOST:$DIR/secrets/apple-signin.p8"
ssh "$HOST" "chown 1000:1000 $DIR/secrets/apple-signin.p8 && chmod 600 $DIR/secrets/apple-signin.p8
  cd $DIR
  if grep -q '^APPLE_SIGNIN_KEY_ID=' .env; then sed -i 's/^APPLE_SIGNIN_KEY_ID=.*/APPLE_SIGNIN_KEY_ID=$KEY_ID/' .env
  else echo 'APPLE_SIGNIN_KEY_ID=$KEY_ID' >> .env; fi
  docker compose up -d --force-recreate api >/dev/null 2>&1
  for i in \$(seq 1 30); do r=\$(curl -fsS http://127.0.0.1:6020/dronpolice-core/health 2>/dev/null) && { echo \"  salud: \$r\"; break; }; sleep 2; done
  docker compose logs --tail 30 api | grep -E '\[apple\]' | tail -1"

echo "Apple sólo deja bajar esta llave una vez: guárdala en tu gestor de contraseñas antes de borrarla."
read -r -p "¿Borrar la copia local ($ARCHIVO)? [s/N] " r
if [[ "$r" =~ ^[sS]$ ]]; then rm -f "$ARCHIVO" && echo "Copia local borrada."; fi
