#!/usr/bin/env bash
# The CAMIS backend's full suite: build apps/cms-camis from this working tree at site.json's CAMIS
# commit, then test.sh (php -l, the app's tests, boot on SQLite, site.json's checks and the
# conformance run against camis). Run by .github/workflows/camis.yml and by hand:
#
#   camis-ci/scripts/ci.sh [<domain dir>]     default: api-dev.sitlab.dev
#
# CAMIS_LOCAL=<camis checkout> builds with a local CAMIS instead. Needs php 8.3, composer, node,
# pnpm and jq; no secrets. build.sh, test.sh and verify.sh are copies of camis-servers' scripts.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(git -C "$HERE" rev-parse --show-toplevel)"
DIR="${1:-api-dev.sitlab.dev}"
SOURCE_LOCAL="$REPO" "$HERE/build.sh" "$DIR"
"$HERE/test.sh" "$DIR"
