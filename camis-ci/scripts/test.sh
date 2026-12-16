#!/usr/bin/env bash
# The test half of the full suite, for one domain built by build.sh (not --prod).
#
#   scripts/test.sh <domain dir>
#
# php -l over the app, the generated app's own tests, then boot it on SQLite with throwaway keys
# and run site.json's checks and the source repo's conformance command against it. Production
# secrets are never needed or read.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR="${1:?usage: test.sh <domain dir>}"
SITE="$ROOT/$DIR/site.json"
DOMAIN="$(jq -r .domain "$SITE")"
REPO="$(jq -r .source.repo "$SITE")"
WORK="$ROOT/.work/$DOMAIN"
APP="$(readlink -f "$WORK/app")"
SRC="$ROOT/.cache/src/$REPO"
[ -f "$WORK/source-dir" ] && SRC="$(cat "$WORK/source-dir")" # SOURCE_LOCAL builds
log() { echo "test[$DOMAIN]: $*" >&2; }

log "php -l"
find "$APP" -name '*.php' -not -path '*/vendor/*' -not -path '*/storage/*' -print0 \
  | xargs -0 -n 50 -P 4 php -l -n >/dev/null

# A throwaway environment: SQLite in the work folder, keys generated for this run only.
cd "$APP"
cp .env.example .env
DB="$WORK/test.sqlite"
rm -f "$DB" && touch "$DB"
set_env() { if grep -q "^$1=" .env; then sed -i "s|^$1=.*|$1=$2|" .env; else echo "$1=$2" >> .env; fi; }
set_env APP_ENV testing
set_env APP_DEBUG true
set_env DB_CONNECTION sqlite
set_env DB_DATABASE "$DB"
set_env QUEUE_CONNECTION sync
set_env MAIL_MAILER array
# Strapi-style keys some CAMIS builds read; random per run.
for k in JWT_SECRET ADMIN_JWT_SECRET API_TOKEN_SALT TRANSFER_TOKEN_SALT ENCRYPTION_KEY; do
  grep -q "^$k=" .env && set_env "$k" "$(head -c 32 /dev/urandom | base64 | tr -d '\n/+=')"
done
php artisan key:generate --force -q
# site.json's conformance.testEnv: local stand-ins for the test run only (a model stub's URL, a mode).
while IFS=$'\t' read -r k v; do [ -n "$k" ] && set_env "$k" "$v"; done \
  < <(jq -r '.conformance.testEnv // {} | to_entries[] | [.key, .value] | @tsv' "$SITE")

if [ -d tests ] && find tests -name '*Test.php' | grep -q .; then
  log "php artisan test"
  php artisan test --stop-on-failure
fi

log "schema"
if php artisan list --raw | grep -q '^camis:schema-sync'; then php artisan camis:schema-sync --force -q; else php artisan migrate --force -q; fi
# CAMIS f3937f8's schema-sync skips the role seeder on an empty database (it only migrates), so a
# first deploy would have no roles; seed them here and in activate-release.sh. The seeder only adds.
[ -f database/seeders/RolePermissionSeeder.php ] && php artisan db:seed --class='Database\Seeders\RolePermissionSeeder' --force -q

PORT="$(( 20000 + RANDOM % 20000 ))"
URL="http://127.0.0.1:$PORT"
log "booting on $URL"
# PHP's built-in server, from public/ as on the host, with PHP's own body parsing off as the app's
# public/.user.ini asks (the built-in server does not read .user.ini): repeated upload fields then
# reach the app whole. artisan serve would drop the -d setting in its worker processes.
(cd public && exec php -d enable_post_data_reading=0 -S "127.0.0.1:$PORT" \
  ../vendor/laravel/framework/src/Illuminate/Foundation/resources/server.php) > "$WORK/serve.log" 2>&1 &
SERVER=$!
trap 'kill $SERVER 2>/dev/null || true; pkill -P $SERVER 2>/dev/null || true' EXIT
for _ in $(seq 1 60); do curl -fs -o /dev/null "$URL/up" 2>/dev/null && break; curl -s -o /dev/null "$URL/" && break; sleep 0.5; done

"$ROOT/scripts/verify.sh" "$DIR" "$URL"

CMD="$(jq -r '.conformance.cmd // empty' "$SITE")"
if [ -n "$CMD" ]; then
  VAR="$(jq -r .conformance.urlEnv "$SITE")"
  TOKEN_VAR="$(jq -r '.conformance.tokenEnv // empty' "$SITE")"
  extra=()
  if [ -n "$TOKEN_VAR" ]; then
    extra=("$TOKEN_VAR=$(php artisan camis:token "conformance-$$" --type=full-access --description='camis-servers test.sh, throwaway database' | tail -n 1)")
  fi
  log "conformance: $CMD"
  (cd "$SRC" && env "$VAR=$URL" "${extra[@]}" bash -c "$CMD")
fi
log "passed"
