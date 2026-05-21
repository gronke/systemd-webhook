# methods/tls

mTLS transport: clients connect over TLS with a certificate signed by your
trusted CA; the server pins on that CA (and optionally on specific peer
names) and terminates TLS via `stunnel`. After the handshake, plaintext is
piped to `$HOOK`.

Unlike [`../aes/`](../aes/README.md), TLS gives you authenticated encryption
(per cipher suite), forward secrecy, and mutual authentication.

## Files

- `tls.sh` — generates an `stunnel` config from env + credentials and execs
  `stunnel`.
- `tls@.socket` — TCP listener on `%i`, `Accept=no` (the listening FD is
  passed to stunnel, which does its own accept + per-connection fork).
- `tls@.service` — long-running stunnel process per port. Stunnel forks a
  fresh `$HOOK` per accepted connection.

## Prerequisites

```sh
sudo apt install stunnel4
```

stunnel 5.50+ supports the `accept = SYSTEMD:0` form used here. Debian 13 /
Ubuntu 24.04 ship a new enough version.

## One-time setup

You need:

1. A server certificate + private key (combined PEM) — `TLS_HOST_KEY`.
2. A CA certificate that signs your authorised clients' certificates —
   `TLS_TRUSTED_CA`.

Encrypt the host key at rest with `systemd-creds`. The CA is public and can
live in a regular file.

```sh
sudo mkdir -p /etc/credstore.encrypted /etc/systemd-webhook
sudo systemd-creds encrypt --name=TLS_HOST_KEY \
    /path/to/server-cert-and-key.pem \
    /etc/credstore.encrypted/systemd-webhook.tls-host-key
sudo cp /path/to/trusted-ca.pem /etc/systemd-webhook/trusted-ca.pem
sudo chmod 0644 /etc/systemd-webhook/trusted-ca.pem
```

`server-cert-and-key.pem` is the concatenation of:

```
-----BEGIN CERTIFICATE-----
...server cert...
-----END CERTIFICATE-----
-----BEGIN PRIVATE KEY-----
...server private key...
-----END PRIVATE KEY-----
```

## Enable on a port

```sh
sudo systemctl daemon-reload
sudo systemctl enable --now tls@9002.socket
```

## Optional: pin specific client names

```sh
sudo systemctl edit tls@.service
```

```ini
[Service]
Environment=TLS_TRUSTED_CLIENTS=alice.example.org bob.example.org
```

This is added as `checkHost = ...` lines in the generated stunnel config —
the certificate must validate against the CA AND its CN/SAN must match one of
the listed names.

## Client side

The client needs its own certificate signed by the same CA, plus the server's
CA cert (or the server cert) to verify the server. With `openssl s_client`:

```sh
printf '%s' 'hello' \
  | openssl s_client \
      -connect target-host:9002 \
      -CAfile server-ca.pem \
      -cert client.pem \
      -key client.key \
      -quiet -no_ign_eof
```

The plaintext request goes in over stdin; the plaintext response comes back
on stdout.

## Wire your own hook

```sh
sudo systemctl edit tls@.service
```

```ini
[Service]
Environment=HOOK=/usr/local/bin/my-hook
```

`my-hook` reads/writes plaintext — the hook never sees TLS. See
[../../examples/echo/README.md](../../examples/echo/README.md) for the
contract.

## Differences from `aes/`

- `aes` is per-connection: each request spawns its own short-lived service
  instance, killed by `RuntimeMaxSec=30s` if it stalls.
- `tls` is one long-running stunnel process per port, which forks a fresh
  hook per accepted connection. The service instance lives as long as the
  socket is enabled.
- Both terminate the chosen transport before invoking the hook, so the hook
  contract is identical.
