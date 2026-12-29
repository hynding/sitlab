#!/usr/bin/env bash
# Builds the PWA (apps/web) and publishes it to an environment's web folder over SSH. The deploy
# workflow runs it for dev; from your own machine it does the same publish without waiting for Actions.
#
#   scripts/publish-web.sh dev               build, check the web folder, show what changes, ask, publish
#   scripts/publish-web.sh dev --rollback    put back the build that was live before the last publish
#
# Settings: environment variables (the workflow sets them), or one file each in
# ~/.config/sitlab/<env>/ (or $SITLAB_SETTINGS/<env>/), readable by you alone. A set variable wins.
#
#   variable              file                 what
#   DEPLOY_HOST           ssh-host             the SSH host that serves the site
#   DEPLOY_USER           ssh-user             the SSH user that owns the site
#   SSH_KEY_FILE          ssh-key              the private deploy key (a file path)
#   SSH_KNOWN_HOSTS_FILE  known-hosts          the host's pinned key line (a file path)
#   WEB_PATH              web-path             the web folder: absolute, or relative to the user's home
#   API_URL               api-url              the API the PWA calls (the environment's API_URL variable)
#   TURNSTILE_SITE_KEY    turnstile-site-key   the sign-up captcha's site key (TURNSTILE_SITE_KEY variable)
#   SITE_URL              site-url             optional: the site, to check the new build is served
#
# Before it changes anything it checks that the folder holds a Sitlab build and no API app, shows
# what the copy would add, change and delete, and keeps the live build beside the folder as
# .<folder>.previous, which --rollback copies back. YES=1 skips the question (the workflow sets it).
# From your machine it refuses while a deploy run for the same branch is queued or running.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
die() { echo "publish-web: $*" >&2; exit 1; }

ENV_NAME="${1:-}"
MODE="${2:-publish}"
case "$ENV_NAME" in
  dev) BRANCH=dev ;;
  production) BRANCH=main ;;
  *) sed -n '2,23p' "$0" >&2; exit 2 ;;
esac
case "$MODE" in publish|--rollback) ;; *) die "unknown option $MODE" ;; esac

SETTINGS="${SITLAB_SETTINGS:-$HOME/.config/sitlab}/$ENV_NAME"
setting() { # <variable> <file> [optional]: the variable, else the file's content
  local value="${!1:-}"
  if [ -z "$value" ] && [ -f "$SETTINGS/$2" ]; then value="$(cat "$SETTINGS/$2")"; fi
  [ -n "$value" ] || [ "${3:-}" = optional ] || die "$1 is not set (variable $1, or file $SETTINGS/$2)"
  printf '%s' "$value"
}
path_setting() { # <variable> <file>: a file path, from the variable or the settings folder
  local value="${!1:-}"
  [ -n "$value" ] || value="$SETTINGS/$2"
  [ -s "$value" ] || die "$1 is not set (variable $1, or file $SETTINGS/$2)"
  printf '%s' "$value"
}

HOST="$(setting DEPLOY_HOST ssh-host)"
USER_NAME="$(setting DEPLOY_USER ssh-user)"
KEY="$(path_setting SSH_KEY_FILE ssh-key)"
KNOWN="$(path_setting SSH_KNOWN_HOSTS_FILE known-hosts)"
WEB="$(setting WEB_PATH web-path)"
SITE="$(setting SITE_URL site-url optional)"
WEB="${WEB%/}"
case "$WEB" in ""|/|.|..|'~'*|*..*) die "WEB_PATH '$WEB' is not a web folder path" ;; esac
PREV="$(dirname "$WEB")/.$(basename "$WEB").previous"

SSH=(ssh -i "$KEY" -o IdentitiesOnly=yes -o UserKnownHostsFile="$KNOWN" -o StrictHostKeyChecking=yes -o BatchMode=yes)
TARGET="$USER_NAME@$HOST"
remote() { "${SSH[@]}" "$TARGET" "$@"; }

# Refuses a folder that holds no Sitlab build, or that holds an API app (whose files a copy would delete).
check_folder() { # <folder>
  remote bash -s -- "$(printf '%q' "$1")" <<'EOF'
set -e
cd "$1" 2>/dev/null || { echo "publish-web: no folder $1 on the host" >&2; exit 1; }
for f in artisan composer.json .env vendor bin/strapi package.json; do
  [ ! -e "$f" ] || { echo "publish-web: $1 holds $f, so it is not the web folder" >&2; exit 1; }
done
grep -q '<title>Sitlab</title>' index.html 2>/dev/null \
  || { echo "publish-web: $1 holds no Sitlab build (index.html)" >&2; exit 1; }
EOF
}

# Shows a dry run's list of what a copy over the web folder would add, change and delete, then asks.
show_and_ask() { # <what> <rsync --itemize-changes output>
  local deletes
  deletes="$(grep -c '^\*deleting' <<< "$2" || true)"
  echo "publish-web: $1 to $TARGET:$WEB" >&2
  echo "publish-web: $(grep -vc '^\*deleting' <<< "$2" || true) files to add or change, $deletes to delete" >&2
  [ "$deletes" = 0 ] || { echo "publish-web: deletes (first 15):" >&2; grep '^\*deleting' <<< "$2" | head -n 15 >&2; }
  if [ "${YES:-}" != 1 ]; then
    local answer
    read -r -p "publish-web: type yes to go ahead: " answer
    [ "$answer" = yes ] || die "stopped; nothing changed"
  fi
}

served_check() { # compares the site's index.html with <file>
  [ -n "$SITE" ] || return 0
  local got
  for _ in 1 2 3 4 5; do
    got="$(curl -fsS --max-time 20 "${SITE%/}/index.html" 2>/dev/null || true)"
    [ "$got" = "$(cat "$1")" ] && { echo "publish-web: $SITE serves the new build" >&2; return 0; }
    sleep 3
  done
  die "$SITE does not serve the build that was copied (a cache can take a minute: check it by hand)"
}

if [ -z "${GITHUB_ACTIONS:-}" ] && command -v gh >/dev/null; then
  running="$(gh run list --workflow deploy.yml --branch "$BRANCH" --limit 20 --json status --jq '[.[] | select(.status != "completed")] | length')"
  [ "$running" = 0 ] || die "a deploy run for $BRANCH is queued or running on GitHub: wait for it, or cancel it (gh run list --workflow deploy.yml --branch $BRANCH)"
elif [ -z "${GITHUB_ACTIONS:-}" ]; then
  die "gh is needed to check that no deploy run for $BRANCH is queued or running (brew install gh)"
fi

if [ "$MODE" = --rollback ]; then
  check_folder "$WEB"
  check_folder "$PREV" || die "no earlier build kept at $PREV"
  # rsync can't copy between two remote paths, so the host compares and copies its kept build itself.
  show_and_ask "putting back the earlier build" "$(remote bash -s -- "$(printf '%q' "$PREV")" "$(printf '%q' "$WEB")" <<'EOF'
rsync -an --delete --itemize-changes --exclude '/.well-known/' "$1/" "$2/"
EOF
)"
  remote bash -s -- "$(printf '%q' "$PREV")" "$(printf '%q' "$WEB")" <<'EOF'
set -e
rsync -a --delete --exclude '/.well-known/' "$1/" "$2/"
EOF
  echo "publish-web: the earlier build is back in $WEB" >&2
  exit 0
fi

API="$(setting API_URL api-url)"
SITE_KEY="$(setting TURNSTILE_SITE_KEY turnstile-site-key)"
case "$API" in https://?*) ;; *) die "API_URL '$API' is not an https:// address" ;; esac
case "$SITE_KEY" in [0-3]x[A-Za-z0-9_-]*) ;; *) die "TURNSTILE_SITE_KEY does not look like a Turnstile site key" ;; esac
# Site keys are about 24 characters and secret keys about 35: a secret key must never reach the browser.
[ "${#SITE_KEY}" -le 30 ] || die "TURNSTILE_SITE_KEY is ${#SITE_KEY} characters, so it looks like the secret key: use the site key"

if [ -z "${GITHUB_ACTIONS:-}" ]; then
  # Publish what the branch holds: the web app here must match origin/<branch> exactly.
  git -C "$ROOT" fetch -q origin "$BRANCH"
  [ -z "$(git -C "$ROOT" status --porcelain -- apps/web)" ] || die "apps/web has uncommitted changes"
  git -C "$ROOT" diff --quiet "origin/$BRANCH" -- apps/web || die "apps/web differs from origin/$BRANCH"
fi

check_folder "$WEB"

echo "publish-web: building apps/web for $ENV_NAME" >&2
(
  cd "$ROOT/apps/web"
  npm ci --no-audit --no-fund
  VITE_CMS_PHP_URL="$API" VITE_CMS_DEFAULT=php VITE_TURNSTILE_SITE_KEY="$SITE_KEY" npm run build
) >&2
DIST="$ROOT/apps/web/dist"
grep -rqF -- "$SITE_KEY" "$DIST/assets" || die "the build does not hold the site key"
grep -rqF -- "$API" "$DIST/assets" || die "the build does not hold $API"

show_and_ask "publishing apps/web/dist" \
  "$(rsync -an --delete --itemize-changes --exclude '/.well-known/' -e "${SSH[*]}" "$DIST/" "$TARGET:$WEB/")"
remote bash -s -- "$(printf '%q' "$WEB")" "$(printf '%q' "$PREV")" <<'EOF'
set -e
rsync -a --delete --exclude '/.well-known/' "$1/" "$2/"
EOF
echo "publish-web: kept the live build in $PREV" >&2
rsync -az --delete --exclude '/.well-known/' -e "${SSH[*]}" "$DIST/" "$TARGET:$WEB/"
echo "publish-web: published to $WEB" >&2
served_check "$DIST/index.html"
