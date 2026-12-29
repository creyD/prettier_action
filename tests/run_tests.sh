#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
BATS_VERSION="${BATS_VERSION:-v1.12.0}"
BATS_COMMIT="${BATS_COMMIT:-713504bc0224a19b3d7c7958c18dc07f64f54b44}"

if command -v bats >/dev/null 2>&1; then
  BATS="$(command -v bats)"
else
  BATS_DIR="${BATS_DIR:-${TMPDIR:-/tmp}/prettier_action-bats-$BATS_VERSION}"
  if [ ! -x "$BATS_DIR/bin/bats" ]; then
    git clone --depth 1 --branch "$BATS_VERSION" https://github.com/bats-core/bats-core.git "$BATS_DIR"
  fi
  if [ "$(git -C "$BATS_DIR" rev-parse HEAD)" != "$BATS_COMMIT" ]; then
    echo "Unexpected bats-core commit in $BATS_DIR" >&2
    exit 1
  fi
  BATS="$BATS_DIR/bin/bats"
fi

cd "$PROJECT_ROOT"
if [ "$#" -eq 0 ]; then
  set -- tests
fi
exec "$BATS" "$@"
