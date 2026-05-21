# systemd-webhook

Systemd socket-activated webhook handler. Minimal base for invoking a local
script when a remote server opens a TCP connection — with optional symmetric
or asymmetric encryption between them.

A working deployment is `(method) × (hook) × (port)`:

- a **method** wraps the wire format (plain TCP, AES with pre-shared key, or
  TLS with pinned certificates),
- a **hook** is your script: it sees plaintext on stdin and writes plaintext
  to stdout,
- the **port** is encoded in the systemd instance name (`aes@9000.socket`
  listens on 9000).

systemd does everything else: socket activation, per-connection isolation,
journal logging, encrypted-at-rest credentials.

## Methods

- [`methods/plain/`](methods/plain/README.md) — passthrough. No encryption.
  Trusted networks only.
- [`methods/aes/`](methods/aes/README.md) — pre-shared AES-256-CBC + PBKDF2.
  Symmetric secret distributed out of band; stored encrypted at rest via
  `systemd-creds`.
- [`methods/tls/`](methods/tls/README.md) — mTLS with pinned client cert(s).
  Strongest option.

## Examples

Each hook is method-agnostic.

- [`examples/echo/`](examples/echo/README.md) — reflects input back. Smoke
  test for any method.
- [`examples/journal/`](examples/journal/README.md) — fire-and-forget; logs
  to the journal, no response body.
- [`examples/docker-run/`](examples/docker-run/README.md) — pipe the request
  through an ephemeral `docker run -i --rm` container.
- [`examples/podman-run/`](examples/podman-run/README.md) — same, with
  Podman (rootless-friendly).
- [`examples/hardening-landlock/`](examples/hardening-landlock/README.md) — a
  drop-in showing how to tighten the per-connection service with sandboxing
  directives.

## Prerequisites

Debian 13 / Ubuntu 24.04 ship everything you need for the `plain` and `aes`
methods in the base system:

| Need | Comes from |
| ---- | ---------- |
| `systemd` (≥ 250 for `systemd-creds`) | base |
| `bash` | base |
| `openssl` | base |
| `systemd-socket-activate` (for dev mode) | base (`systemd` pkg) |
| `systemd-creds` | base (`systemd` pkg) |
| client-side TCP tool | base (`netcat-openbsd` ships `nc -N`) |

The `tls` method additionally needs `socat`:

```sh
sudo apt install socat
```

## Quickstart (aes happy path)

```sh
git clone <url> /tmp/systemd-webhook && cd /tmp/systemd-webhook
sudo make install

sudo systemd-creds encrypt --name=AES_SECRET - \
    /etc/credstore.encrypted/systemd-webhook.aes-secret <<<'my-shared-secret'

sudo systemctl enable --now aes@9000.socket
```

In a second terminal, watch the per-connection services arrive:

```sh
journalctl -u 'aes@*' -f
```

From the remote (or another shell on the same box):

```sh
AES_SECRET='my-shared-secret' \
  bash -c '
    printf "%s" "hello" \
      | openssl enc -e -aes-256-cbc -pbkdf2 -pass env:AES_SECRET \
      | ncat localhost 9000 \
      | openssl enc -d -aes-256-cbc -pbkdf2 -pass env:AES_SECRET
  '
```

Expected output: `hello`. The default `HOOK` is `examples/echo/echo.sh` so
this round-trips through the echo reflector.

## Try without installing

```sh
mkdir -p /tmp/creds && printf 'hunter2' >/tmp/creds/AES_SECRET

systemd-socket-activate -l 9000 --inetd \
  -E HOOK=$PWD/examples/echo/echo.sh \
  -E CREDENTIALS_DIRECTORY=/tmp/creds \
  $PWD/methods/aes/aes.sh
```

Same client one-liner as above (`AES_SECRET=hunter2`).

## Half-close gotcha

`openssl enc -d` (CBC) reads until EOF before validating the final block. The
client must `shutdown(SHUT_WR)` after sending the request, otherwise the
server-side `openssl` will hang until `RuntimeMaxSec=30s` kills it. In
practice:

- `ncat` and `socat` half-close by default,
- Debian's `nc` (`netcat-openbsd`) needs `-N`,
- programmatic clients call `socket.shutdown(SHUT_WR)` (Python) or
  `(*TCPConn).CloseWrite()` (Go).

## Pointers

- Switch to your own hook: `sudo systemctl edit aes@.service` →
  `Environment=HOOK=/usr/local/bin/my-hook`. See
  [examples/echo/README.md](examples/echo/README.md) for the hook contract.
- Tighten the sandbox:
  [examples/hardening-landlock/README.md](examples/hardening-landlock/README.md).
- The Makefile supports `DESTDIR=` and `PREFIX=` for distribution packaging.

## License

MIT — see [LICENSE](LICENSE).
