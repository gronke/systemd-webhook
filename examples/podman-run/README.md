# examples/podman-run

Same shape as [`../docker-run/`](../docker-run/README.md) but invokes
`podman run` instead of `docker run`. Identical flags work because Podman
mirrors the Docker CLI.

## When to choose Podman over Docker

- **Rootless containers**: run the systemd service as a non-root `User=` and
  Podman will set up rootless namespaces with no daemon.
- **No daemon dependency**: Podman invocations are direct `exec` calls,
  which is closer to systemd's per-connection model. No long-running
  container daemon to watch.

## Rootless service caveat

If you set `User=podmanuser` in the unit, that user needs:

- a UID/GID range in `/etc/subuid` / `/etc/subgid`,
- `loginctl enable-linger podmanuser` so systemd-user instances stay alive
  between connections (otherwise rootless networking races may surface).

For a quick start, leave `User=root` (Podman runs as root containers) and add
the rootless setup later.

## Wiring

```sh
sudo systemctl edit aes@.service
```

```ini
[Service]
Environment=HOOK=/usr/local/libexec/systemd-webhook/examples/podman-run/podman-run.sh
Environment=IMAGE=quay.io/example/my-handler:latest
# Environment=CMD=/usr/local/bin/handle --json
```

## Quick smoke test

```sh
IMAGE=docker.io/library/alpine CMD='/bin/cat' \
  /usr/local/libexec/systemd-webhook/examples/podman-run/podman-run.sh <<<'hello'
```

Expected output: `hello`.
