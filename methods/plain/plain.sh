#!/usr/bin/env bash
# plain method: no transport encoding. Hand stdin/stdout straight to $HOOK.
set -euo pipefail

: "${HOOK:?HOOK is required (absolute path to the hook script)}"

if [[ ! -x "$HOOK" ]]; then
	echo "plain: HOOK '$HOOK' is not executable" >&2
	exit 64
fi

exec "$HOOK"
