#!/usr/bin/env bash
# Fire-and-forget hook: log stdin to the journal (via stderr), produce no
# response body. Useful for one-way webhooks where the caller only needs
# delivery confirmation, not a payload back.
set -euo pipefail

while IFS= read -r line; do
	printf '%s\n' "$line" >&2
done
