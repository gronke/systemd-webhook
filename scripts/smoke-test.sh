#!/usr/bin/env bash
# Local end-to-end smoke test:
#   - launch systemd-socket-activate against methods/aes/aes.sh with HOOK=echo
#   - send an AES-encrypted "hello" from a client
#   - decrypt the response and compare
# Requires: systemd-socket-activate, openssl, bash, and either nc or ncat.
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "$0")/.." && pwd)
PORT=${PORT:-19900}
SECRET=${SECRET:-smoke-test-secret}
PAYLOAD=${PAYLOAD:-hello-systemd-webhook}

if command -v ncat >/dev/null 2>&1; then
	NC_CMD=(ncat localhost "$PORT")
elif nc -h 2>&1 | grep -q -- '-N'; then
	NC_CMD=(nc -N localhost "$PORT")
else
	echo "no usable nc/ncat (need ncat from nmap, or nc with -N support)" >&2
	exit 2
fi

cleanup() {
	if [[ -n "${ACT_PID:-}" ]] && kill -0 "$ACT_PID" 2>/dev/null; then
		kill "$ACT_PID" 2>/dev/null || true
		wait "$ACT_PID" 2>/dev/null || true
	fi
}
trap cleanup EXIT

systemd-socket-activate -l "$PORT" --inetd \
	-E "AES_SECRET=$SECRET" \
	-E "AES_ALGORITHM=256" \
	-E "HOOK=$REPO_ROOT/examples/echo/echo.sh" \
	-E "CREDENTIALS_DIRECTORY=$REPO_ROOT/scripts/.smoke-creds" \
	"$REPO_ROOT/methods/aes/aes.sh" &
ACT_PID=$!

# Seed a fake credential directory because aes.sh reads $CREDENTIALS_DIRECTORY/AES_SECRET.
mkdir -p "$REPO_ROOT/scripts/.smoke-creds"
printf '%s' "$SECRET" >"$REPO_ROOT/scripts/.smoke-creds/AES_SECRET"

# Wait briefly for the listener to bind.
for _ in 1 2 3 4 5; do
	if (echo >/dev/tcp/localhost/"$PORT") 2>/dev/null; then break; fi
	sleep 0.2
done

response=$(
	printf '%s' "$PAYLOAD" \
		| AES_SECRET="$SECRET" openssl enc -e -aes-256-cbc -pbkdf2 -pass env:AES_SECRET \
		| "${NC_CMD[@]}" \
		| AES_SECRET="$SECRET" openssl enc -d -aes-256-cbc -pbkdf2 -pass env:AES_SECRET
)

rm -rf "$REPO_ROOT/scripts/.smoke-creds"

if [[ "$response" == "$PAYLOAD" ]]; then
	echo "PASS  round-trip echo: '$response'"
	exit 0
else
	echo "FAIL  expected '$PAYLOAD', got '$response'"
	exit 1
fi
