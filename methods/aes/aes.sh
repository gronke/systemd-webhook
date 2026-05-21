#!/usr/bin/env bash
# AES method: decrypt stdin with a pre-shared key, pipe plaintext to $HOOK,
# encrypt the hook's stdout back over stdout. Pre-shared key is read from a
# systemd credential file ($CREDENTIALS_DIRECTORY/AES_SECRET).
set -euo pipefail

: "${HOOK:?HOOK is required (absolute path to the hook script)}"
: "${CREDENTIALS_DIRECTORY:?CREDENTIALS_DIRECTORY is required (set by systemd LoadCredential*)}"

ALGO=${AES_ALGORITHM:-256}
case "$ALGO" in
	128 | 192 | 256) ;;
	*)
		echo "aes: AES_ALGORITHM must be one of 128, 192, 256 (got '$ALGO')" >&2
		exit 64
		;;
esac

SECRET_FILE="$CREDENTIALS_DIRECTORY/AES_SECRET"
if [[ ! -s "$SECRET_FILE" ]]; then
	echo "aes: credential file '$SECRET_FILE' missing or empty" >&2
	exit 64
fi

if [[ ! -x "$HOOK" ]]; then
	echo "aes: HOOK '$HOOK' is not executable" >&2
	exit 64
fi

cipher="aes-${ALGO}-cbc"

openssl enc -d -"$cipher" -pbkdf2 -pass "file:$SECRET_FILE" \
	| "$HOOK" \
	| openssl enc -e -"$cipher" -pbkdf2 -pass "file:$SECRET_FILE"

# Propagate the first non-zero exit in the pipeline.
status=("${PIPESTATUS[@]}")
for s in "${status[@]}"; do
	if [[ "$s" -ne 0 ]]; then exit "$s"; fi
done
