#!/usr/bin/env bash
# Respaldo de PostgreSQL de DronePolice (pg_dump formato custom) con retención por días.
# Uso en el servidor, desde /opt/dronepolice: scripts/backup-db.sh
# Variables: BACKUP_DIR (/var/backups/dronepolice), BACKUP_KEEP_DAYS (14).
set -euo pipefail
cd "$(dirname "$0")/.."

BACKUP_DIR="${BACKUP_DIR:-/var/backups/dronepolice}"
KEEP_DAYS="${BACKUP_KEEP_DAYS:-14}"
FILE="$BACKUP_DIR/dronepolice-$(date -u +%Y%m%d-%H%M%S).dump"

umask 077
mkdir -p "$BACKUP_DIR"
docker compose exec -T db sh -c 'pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc --no-owner' > "$FILE.partial"
# Un respaldo sólo cuenta si pg_restore puede leer su índice.
docker compose exec -T db pg_restore --list < "$FILE.partial" > /dev/null
mv "$FILE.partial" "$FILE"

find "$BACKUP_DIR" -name 'dronepolice-*.dump' -type f -mtime +"$KEEP_DAYS" -delete
find "$BACKUP_DIR" -name 'dronepolice-*.partial' -type f -mmin +60 -delete
echo "$(date -Is) respaldo OK: $FILE ($(du -h "$FILE" | cut -f1))"
