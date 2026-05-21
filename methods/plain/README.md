# methods/plain

Passthrough transport. The accepted TCP connection is wired straight to the hook
script — no framing, no encryption, no auth. Useful for trusted networks
(loopback, private VPN) and for testing.

## Files

- `plain.sh` — `exec "$HOOK"`. That is the entire method.
- `plain@.socket` — listens on TCP `%i` (the instance name is the port number).
  `Accept=yes` makes systemd spawn one service instance per connection.
- `plain@.service` — per-connection service. Stdin/stdout are the TCP socket;
  stderr goes to the journal.

## Install & enable on one port

```sh
sudo make -C /path/to/systemd-webhook install
sudo systemctl enable --now plain@9000.socket
```

Multiple ports run side-by-side: `plain@9001.socket`, `plain@9002.socket`, ...

## Wire your own hook

The default `HOOK` points at `examples/echo/echo.sh`. Override it with a
systemd drop-in:

```sh
sudo systemctl edit plain@.service
```

```ini
[Service]
Environment=HOOK=/usr/local/bin/my-hook
```

`my-hook` reads request bytes on stdin and writes response bytes on stdout.
See `../examples/echo/README.md` for the contract.

## Verify

In one shell (no install required):

```sh
systemd-socket-activate -l 9000 --inetd \
  -E HOOK=$PWD/examples/echo/echo.sh \
  $PWD/methods/plain/plain.sh
```

In another shell:

```sh
printf 'hello\n' | nc -N localhost 9000
```

Expected output: `hello`.

On Debian's default `nc` (`netcat-openbsd`), the `-N` flag closes the write
side after stdin EOF. With `ncat` (from `nmap`) or `socat`, the default
behaviour already half-closes correctly.

## When NOT to use this method

If the link is anything other than loopback or a trusted VPN, use
[`../aes/`](../aes/README.md) (pre-shared key) or [`../tls/`](../tls/README.md)
(mTLS).
