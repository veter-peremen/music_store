#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."
file=${BACKUP_FILE:-backup.sql}
if [[ -e "$file" || -L "$file" ]]; then
  echo "Backup already exists: $file" >&2
  exit 1
fi
umask 077
dir=$(dirname -- "$file")
tmp=$(mktemp "$dir/.music-store-backup.XXXXXXXX")
trap 'rm -f -- "$tmp"' EXIT
docker compose exec -T db sh -c 'pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB"' > "$tmp"
test -s "$tmp"
# A hard link publishes the complete dump atomically without overwriting a file.
ln -- "$tmp" "$file"
echo "Backup created: $file"
