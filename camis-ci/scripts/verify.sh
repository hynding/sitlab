#!/usr/bin/env bash
# Runs site.json's checks (path and expected status) against a URL: the live site after a
# deploy (default: site.json url) or the locally booted app in test.sh.
#
#   scripts/verify.sh <domain dir> [<base url>]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR="${1:?usage: verify.sh <domain dir> [<base url>]}"
SITE="$ROOT/$DIR/site.json"
BASE="${2:-$(jq -r .url "$SITE")}"
failed=0
while IFS=$'\t' read -r path want; do
  got="000"
  for _ in 1 2 3; do
    got="$(curl -s -o /dev/null -w '%{http_code}' --max-time 20 "$BASE$path" || true)"
    [ "$got" = "$want" ] && break
    sleep 2
  done
  if [ "$got" = "$want" ]; then echo "verify: $path $got" >&2; else echo "verify: $path wanted $want, got $got" >&2; failed=1; fi
done < <(jq -r '.checks[] | [.path, (.status|tostring)] | @tsv' "$SITE")
exit "$failed"
