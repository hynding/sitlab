#!/usr/bin/env bash
# Builds one domain's CAMIS server from its pinned source and CAMIS commits.
#
#   scripts/build.sh <domain dir> [--prod]
#
# Output: .work/<domain>/app, the Laravel app ready to test (default) or to ship (--prod: no dev
# packages, no tests, no local .env or SQLite file). Nothing here needs a production secret.
#
# Steps: fetch the source repo and CAMIS at the refs in site.json (cached in .cache/), copy the
# source's CAMIS project, lay the domain's overlay/ (if any) over its protected/ folder, scaffold
# the Laravel host app once (cached), camis build, then composer install against the domain's
# composer.lock (written on the first build: commit it, so every later build is the same).
#
# Private source repos: set SOURCE_TOKEN to a read-only token, or let git use your own credentials.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR="${1:?usage: build.sh <domain dir> [--prod]}"
PROD="${2:-}"
SITE="$ROOT/$DIR/site.json"
[ -f "$SITE" ] || { echo "build: no $DIR/site.json" >&2; exit 1; }

DOMAIN="$(jq -r .domain "$SITE")"
REPO="$(jq -r .source.repo "$SITE")"
SRC_PATH="$(jq -r .source.path "$SITE")"
SRC_REF="$(jq -r .source.ref "$SITE")"
CAMIS_REF="$(jq -r .camis.ref "$SITE")"
PHP_PLATFORM="$(jq -r .php "$SITE")"

CACHE="$ROOT/.cache"
WORK="$ROOT/.work/$DOMAIN"
log() { echo "build[$DOMAIN]: $*" >&2; }

# git fetch of one commit into a cached repo, with SOURCE_TOKEN as a header (never in a URL).
fetch_at() { # <repo> <ref> <dir>
  local repo="$1" ref="$2" dir="$3" auth=()
  if [ -n "${SOURCE_TOKEN:-}" ]; then
    auth=(-c "http.https://github.com/.extraheader=AUTHORIZATION: basic $(printf 'x-access-token:%s' "$SOURCE_TOKEN" | base64 | tr -d '\n')")
  fi
  mkdir -p "$dir"
  if [ ! -d "$dir/.git" ]; then
    git -C "$dir" init -q
    git -C "$dir" remote add origin "https://github.com/$repo.git"
  fi
  if ! git -C "$dir" cat-file -e "$ref^{commit}" 2>/dev/null; then
    log "fetching $repo at ${ref:0:12}"
    git "${auth[@]}" -C "$dir" fetch -q --depth 1 origin "$ref"
  fi
  git -C "$dir" -c advice.detachedHead=false checkout -q --force "$ref"
  git -C "$dir" clean -qfdx -e node_modules -e vendor
}

# 1. CAMIS at its ref, with its workspace packages installed (the CLI runs from TypeScript).
#    CAMIS_LOCAL=<checkout> builds with a local CAMIS working tree instead, for developing a CAMIS
#    fix against a site; such a build is never shipped (deploy.yml does not set it).
if [ -n "${CAMIS_LOCAL:-}" ]; then
  CAMIS="$(cd "$CAMIS_LOCAL" && pwd)"
  log "using the local CAMIS at $CAMIS ($(git -C "$CAMIS" rev-parse --short HEAD), not site.json's ${CAMIS_REF:0:7})"
else
  CAMIS="$CACHE/camis/$CAMIS_REF"
  fetch_at hynding/camis "$CAMIS_REF" "$CAMIS"
fi
if [ ! -f "$CAMIS/node_modules/.modules.yaml" ]; then
  log "installing CAMIS packages"
  (cd "$CAMIS" && pnpm install --frozen-lockfile --ignore-scripts --reporter=silent)
fi
camis() { node "$CAMIS/packages/cli/bin/camis.mjs" "$@"; }

# 2. The source repo at its ref; the CAMIS project is copied so the cache stays clean.
#    SOURCE_LOCAL=<checkout> builds from a local working tree of the source repo instead, for a
#    source change not pushed yet; like CAMIS_LOCAL, such a build is never shipped.
if [ -n "${SOURCE_LOCAL:-}" ]; then
  SRC="$(cd "$SOURCE_LOCAL" && pwd)"
  log "using the local source at $SRC ($(git -C "$SRC" rev-parse --short HEAD), not site.json's ${SRC_REF:0:7})"
else
  SRC="$CACHE/src/$REPO"
  fetch_at "$REPO" "$SRC_REF" "$SRC"
fi
mkdir -p "$WORK"
echo "$SRC" > "$WORK/source-dir"
[ -f "$SRC/$SRC_PATH/camis.config.json" ] || { log "no camis.config.json in $REPO/$SRC_PATH at ${SRC_REF:0:7}"; exit 1; }
rm -rf "$WORK/project"
mkdir -p "$WORK"
cp -a "$SRC/$SRC_PATH" "$WORK/project"
CONFIG="$WORK/project/camis.config.json"

# 3. The domain's overlay/ (hand-written code that lives here, not in the source repo).
PROTECTED="$(jq -r '.protected // "./protected"' "$CONFIG")"
if [ -d "$ROOT/$DIR/overlay" ]; then
  log "laying $DIR/overlay over $PROTECTED"
  mkdir -p "$WORK/project/$PROTECTED"
  cp -a "$ROOT/$DIR/overlay/." "$WORK/project/$PROTECTED/"
fi

# 4. The Laravel host app: the first filament target in camis.config.json.
OUT="$(jq -r '[.targets[] | select(.target == "filament")][0].out' "$CONFIG")"
STORAGE="$(jq -r '[.targets[] | select(.target == "filament")][0].storageLayout // "laravel"' "$CONFIG")"
NAME="$(jq -r '[.targets[] | select(.target == "filament")][0].projectName // "cms"' "$CONFIG")"
[ "$OUT" != null ] || { log "camis.config.json has no filament target"; exit 1; }
APP="$WORK/project/$OUT"
# Keyed by the CAMIS commit too: a scaffold made by one CAMIS is not reused by another.
SCAFFOLD="$CACHE/scaffold/$DOMAIN-$STORAGE-$(git -C "$CAMIS" rev-parse --short=12 HEAD)"
if [ ! -f "$SCAFFOLD/composer.json" ]; then
  log "scaffolding the Laravel host app ($STORAGE storage; composer create-project, a few minutes)"
  rm -rf "$SCAFFOLD"
  mkdir -p "$(dirname "$SCAFFOLD")"
  args=(scaffold filament "$SCAFFOLD" --name "$NAME")
  [ "$STORAGE" = strapi ] && args+=(--storage strapi)
  (cd "$WORK/project" && camis "${args[@]}")
fi
rm -rf "$APP"
mkdir -p "$(dirname "$APP")"
cp -a "$SCAFFOLD" "$APP"

log "camis build"
(cd "$WORK/project" && camis build --config camis.config.json)

# 5. Dependencies, resolved for the host's PHP, locked by the domain's composer.lock.
(cd "$APP" && composer config platform.php "$PHP_PLATFORM" >/dev/null)
if [ -f "$ROOT/$DIR/composer.lock" ]; then
  cp "$ROOT/$DIR/composer.lock" "$APP/composer.lock"
  dev=(); [ "$PROD" = --prod ] && dev=(--no-dev --optimize-autoloader)
  (cd "$APP" && composer install --no-interaction --no-progress --prefer-dist "${dev[@]}")
else
  log "no $DIR/composer.lock yet: resolving one (commit it with the next VERSION)"
  (cd "$APP" && composer update --no-interaction --no-progress --no-audit --prefer-dist)
  cp "$APP/composer.lock" "$ROOT/$DIR/composer.lock"
  if [ "$PROD" = --prod ]; then (cd "$APP" && composer install --no-interaction --no-dev --optimize-autoloader); fi
fi

if [ "$PROD" = --prod ]; then
  rm -rf "$APP/tests" "$APP/.env" "$APP/database/database.sqlite" "$APP/storage"
fi
ln -sfn "$(readlink -m "$APP")" "$WORK/app"
log "built $WORK/app (source $(git -C "$SRC" rev-parse --short HEAD), CAMIS $(git -C "$CAMIS" rev-parse --short HEAD))"
