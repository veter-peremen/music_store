#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."
command -v docker >/dev/null
command -v python3 >/dev/null
docker compose version >/dev/null
docker info >/dev/null

# All destructive operations below are limited to these unique temporary projects.
suffix="${USER:-check}-$$-$(date +%s)"
suffix=$(printf '%s' "$suffix" | tr '[:upper:]_' '[:lower:]-' | tr -cd 'a-z0-9-')
project="lab4check-$suffix"
restore_project="lab4restore-$suffix"
tmp=$(mktemp -d)
export DB_USER=labcheck DB_NAME=labcheck DB_PASSWORD="labcheck-$suffix" APP_DB_HOST=db APP_PORT=0 APP_IMAGE="music-store-check:$suffix"
c() { docker compose -p "$project" "$@"; }
r() { docker compose -p "$restore_project" "$@"; }
cleanup() {
  r down --volumes --remove-orphans >/dev/null 2>&1 || true
  c down --volumes --remove-orphans >/dev/null 2>&1 || true
  docker image rm "$APP_IMAGE" >/dev/null 2>&1 || true
  rm -rf -- "$tmp"
}
trap cleanup EXIT

c config --format json | python3 scripts/container-policy.py
c up -d --build --wait --wait-timeout 180
address=$(c port app 3000)
test -n "$address" || { echo 'Application port is not published' >&2; exit 1; }
python3 -c 'import sys, urllib.request; urllib.request.build_opener(urllib.request.ProxyHandler({})).open("http://" + sys.argv[1] + "/health/ready", timeout=5).read()' "$address"
uid=$(c exec -T app id -u)
test "$uid" != 0 || { echo 'Application runs as root' >&2; exit 1; }
c run --rm --no-deps app ./node_modules/.bin/knex migrate:latest
c exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"' <<'SQL'
CREATE TABLE lab4_check (value text NOT NULL);
INSERT INTO lab4_check VALUES ('persisted');
SQL
old_image=$(docker image inspect -f '{{.Id}}' "$APP_IMAGE")
cp Dockerfile "$tmp/Dockerfile"
printf '\nLABEL lab4.check="%s"\n' "$suffix" >> "$tmp/Dockerfile"
docker build -f "$tmp/Dockerfile" -t "$APP_IMAGE" .
test "$(docker image inspect -f '{{.Id}}' "$APP_IMAGE")" != "$old_image"
c up -d --force-recreate --wait --wait-timeout 180
value=$(c exec -T db sh -c 'psql -At -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT value FROM lab4_check"' | tr -d '\r')
test "$value" = persisted
c exec -T db sh -c 'pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB"' > "$tmp/backup.sql"
r up -d --wait --wait-timeout 180 db
r exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < "$tmp/backup.sql" >/dev/null
value=$(r exec -T db sh -c 'psql -At -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT value FROM lab4_check"' | tr -d '\r')
test "$value" = persisted
id=$(c ps -q app)
c stop -t 20 app
test "$(docker inspect -f '{{.State.ExitCode}}' "$id")" = 0
docker logs "$id" 2>&1 | grep -q 'SIGTERM'
echo 'Container check passed: policy, non-root, migrations, persistence, backup/restore and shutdown.'
