# examples/docker-run

Pipe each request through an ephemeral Docker container. The container is
created fresh per connection (`--rm`), has no network access (`--network=none`),
a read-only root filesystem, and runs with `no-new-privileges`.

The container reads the request body on stdin and writes the response on
stdout. Stderr from the container is captured into the journal by the
surrounding service.

## Wiring

`IMAGE` must be set. `CMD` is optional (overrides the image's default
command).

```sh
sudo systemctl edit aes@.service
```

```ini
[Service]
Environment=HOOK=/usr/local/libexec/systemd-webhook/examples/docker-run/docker-run.sh
Environment=IMAGE=ghcr.io/example/my-handler:latest
# Environment=CMD=/usr/local/bin/handle --json
```

## Requirements

- Docker engine installed and the service's user (root by default) is in the
  `docker` group or otherwise authorised to talk to the daemon.
- Pull the image ahead of time (`docker pull <IMAGE>`); the hook does not pull
  on demand.

## Quick smoke test

Without going through a method, exercise the hook directly:

```sh
IMAGE=alpine CMD='/bin/cat' /usr/local/libexec/systemd-webhook/examples/docker-run/docker-run.sh <<<'hello'
```

Expected output: `hello`.

## Hardening notes

The flags here are conservative defaults. If your image needs network access,
remove `--network=none`. If it needs to write outside `/tmp`, remove
`--read-only` and add a tmpfs or volume mount.
