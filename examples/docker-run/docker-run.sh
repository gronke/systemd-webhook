#!/usr/bin/env bash
# Hook that runs a one-shot Docker container per request. Stdin is piped to
# the container; the container's stdout becomes the response body.
#
# Set IMAGE (required) and optionally CMD via a systemctl edit drop-in:
#
#   [Service]
#   Environment=IMAGE=ghcr.io/example/handler:latest
#   Environment=CMD=/usr/local/bin/handle
set -euo pipefail

: "${IMAGE:?IMAGE is required (container image to run)}"

# shellcheck disable=SC2206  # word-splitting is intentional for $CMD
extra=(${CMD:-})

exec docker run \
	--rm \
	--interactive \
	--network=none \
	--read-only \
	--tmpfs /tmp:rw,nosuid,nodev,size=16m \
	--security-opt=no-new-privileges \
	"$IMAGE" "${extra[@]}"
