#!/usr/bin/env bash
# Configura el correo de verificación en /opt/dronepolice/.env. Se corre EN EL SERVIDOR, de forma interactiva:
#   ssh -t root@82.180.139.70 /opt/dronepolice/scripts/configurar-smtp.sh dronepolice@nut.com.mx
# Pide la contraseña del buzón sin mostrarla; nunca se escribe en Git, en el chat ni en el historial.
set -euo pipefail
ENV=/opt/dronepolice/.env
USUARIO="${1:-}"
[ -n "$USUARIO" ] || { echo "Uso: $0 buzon@nut.com.mx"; exit 1; }
[ -f "$ENV" ] || { echo "No existe $ENV"; exit 1; }

read -r -s -p "Contraseña de $USUARIO: " CLAVE; echo
[ -n "$CLAVE" ] || { echo "Contraseña vacía, no se cambió nada."; exit 1; }
case "$CLAVE" in *"'"*) echo "La contraseña no puede llevar comilla simple ('). Cámbiala en Hostinger."; exit 1;; esac

# Prueba de autenticación antes de guardar (SMTPS 465).
# La credencial va en un netrc temporal (0600) para que no aparezca en la lista de procesos.
if command -v curl >/dev/null; then
  NETRC="$(umask 077; mktemp)"; ERR="$(umask 077; mktemp)"
  trap 'rm -f "$NETRC" "$ERR"' EXIT
  printf 'machine smtp.hostinger.com login %s password %s\n' "$USUARIO" "$CLAVE" > "$NETRC"
  if ! curl -sS --max-time 20 --url 'smtps://smtp.hostinger.com:465' --netrc-file "$NETRC" -X NOOP -o /dev/null 2>"$ERR"; then
    echo "Hostinger rechazó el usuario o la contraseña:"; cat "$ERR"; exit 1
  fi
  echo "Autenticación SMTP correcta."
fi

umask 077
TMP="$(mktemp)"
grep -v -E '^(SMTP_HOST|SMTP_PORT|SMTP_USER|SMTP_PASSWORD|SMTP_FROM)=' "$ENV" > "$TMP" || true
{
  echo "SMTP_HOST=smtp.hostinger.com"
  echo "SMTP_PORT=465"
  echo "SMTP_USER=$USUARIO"
  echo "SMTP_PASSWORD='$CLAVE'"
  echo "SMTP_FROM='Ciudadano Vigilante <$USUARIO>'"
} >> "$TMP"
mv "$TMP" "$ENV"
chmod 600 "$ENV"
unset CLAVE
echo "Listo: SMTP guardado en $ENV. Se aplica en el siguiente despliegue (o con: cd /opt/dronepolice && docker compose up -d api)."
