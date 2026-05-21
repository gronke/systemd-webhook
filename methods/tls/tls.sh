#!/usr/bin/env bash
# TLS method: terminate mTLS via stunnel, then exec $HOOK with plaintext on
# stdin/stdout. Uses systemd-passed listening socket and credential files.
set -euo pipefail

: "${HOOK:?HOOK is required (absolute path to the hook script)}"
: "${CREDENTIALS_DIRECTORY:?CREDENTIALS_DIRECTORY is required (set by systemd LoadCredential*)}"

HOST_KEY="$CREDENTIALS_DIRECTORY/TLS_HOST_KEY"
TRUSTED_CA="$CREDENTIALS_DIRECTORY/TLS_TRUSTED_CA"

for f in "$HOST_KEY" "$TRUSTED_CA"; do
	if [[ ! -s "$f" ]]; then
		echo "tls: credential file '$f' missing or empty" >&2
		exit 64
	fi
done

if [[ ! -x "$HOOK" ]]; then
	echo "tls: HOOK '$HOOK' is not executable" >&2
	exit 64
fi

if ! command -v stunnel >/dev/null 2>&1; then
	echo "tls: 'stunnel' not found; apt install stunnel4" >&2
	exit 69
fi

CONF=$(mktemp)
trap 'rm -f "$CONF"' EXIT

# stunnel expects 'cert' and 'key' separately, but accepts the same path for
# both if the PEM contains the certificate AND the private key.
{
	cat <<EOF
foreground = yes
output = /dev/stderr
debug = info

[webhook]
accept = SYSTEMD:0
cert = $HOST_KEY
key = $HOST_KEY
CAfile = $TRUSTED_CA
verifyChain = yes
sslVersionMin = TLSv1.2
exec = $HOOK
EOF

	if [[ -n "${TLS_TRUSTED_CLIENTS:-}" ]]; then
		# Pin to specific peer CN/SAN(s). Each entry is OR'd via checkHost.
		# Multiple checkHost lines combine as alternatives.
		for name in $TLS_TRUSTED_CLIENTS; do
			echo "checkHost = $name"
		done
	fi
} >"$CONF"

exec stunnel "$CONF"
