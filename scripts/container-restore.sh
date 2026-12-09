#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."
file=${BACKUP_FILE:-backup.sql}
project=${RESTORE_PROJECT:-}
if [[ ! "$project" =~ ^[a-z0-9][a-z0-9_-]*$ ]]; then
  echo 'Set RESTORE_PROJECT to a new Compose project name (lowercase letters, digits, hyphens or underscores).' >&2
  exit 1
fi
if [[ ! -f "$file" || ! -s "$file" || ! -r "$file" ]]; then
  echo "Backup file is missing, empty or unreadable: $file" >&2
  exit 1
fi
containers=$(docker ps -aq --filter "label=com.docker.compose.project=$project")
volumes=$(docker volume ls -q --filter "label=com.docker.compose.project=$project")
networks=$(docker network ls -q --filter "label=com.docker.compose.project=$project")
if [[ -n "$containers" || -n "$volumes" || -n "$networks" ]]; then
  echo "Compose project already exists: $project; choose a new name." >&2
  exit 1
fi
if docker volume inspect "${project}_pgdata" >/dev/null 2>&1; then
  echo "Volume ${project}_pgdata already exists; choose a new project name." >&2
  exit 1
fi
docker compose -p "$project" up -d --wait --wait-timeout 180 db
echo "Restoring into new volume ${project}_pgdata..."
docker compose -p "$project" exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < "$file"
echo "Restore completed in Compose project $project."
