# methods/aes

Pre-shared-key transport. The remote client encrypts the request with
`openssl enc -aes-256-cbc -pbkdf2` using a shared passphrase. Our wrapper
decrypts on arrival, pipes plaintext to `$HOOK`, encrypts the hook's stdout
with the same key, and writes ciphertext back over the TCP socket.

## Files

- `aes.sh` — three-stage pipeline: `openssl -d | $HOOK | openssl -e`.
- `aes@.socket` — TCP listener on `%i`, `Accept=yes`.
- `aes@.service` — per-connection service. Reads the pre-shared key from a
  systemd-managed credential file (`$CREDENTIALS_DIRECTORY/AES_SECRET`).

## One-time setup

The secret lives encrypted at rest using systemd's credential machinery
(`systemd-creds`). Without TPM2, systemd falls back to an auto-generated host
key in `/var/lib/systemd/credential.secret` — works out of the box.

```sh
sudo mkdir -p /etc/credstore.encrypted
sudo systemd-creds encrypt --name=AES_SECRET - \
	/etc/credstore.encrypted/systemd-webhook.aes-secret <<<'my-shared-secret'
sudo chmod 0600 /etc/credstore.encrypted/systemd-webhook.aes-secret
```

Replace `my-shared-secret` with a strong passphrase, distributed out-of-band
to the remote caller.

## Enable on a port

```sh
sudo systemctl daemon-reload
sudo systemctl enable --now aes@9000.socket
```

Multiple ports: `aes@9001.socket`, `aes@9002.socket`, ... each gets a fresh
per-connection service instance.

## Send a request from the remote side

```sh
AES_SECRET='my-shared-secret' \
  bash -c '
    printf "%s" "your payload" \
      | openssl enc -e -aes-256-cbc -pbkdf2 -pass env:AES_SECRET \
      | ncat target-host 9000 \
      | openssl enc -d -aes-256-cbc -pbkdf2 -pass env:AES_SECRET
  '
```

`ncat` (from `nmap`) and `socat` half-close after stdin EOF by default. With
Debian's default `nc` (`netcat-openbsd`), pass `-N`:

```sh
... | nc -N target-host 9000 | ...
```

For programmatic clients, call `socket.shutdown(SHUT_WR)` (Python) or
`(*TCPConn).CloseWrite()` (Go) after writing the request — `openssl enc -d` on
our side needs EOF to validate the final CBC block.

## Wire your own hook

```sh
sudo systemctl edit aes@.service
```

```ini
[Service]
Environment=HOOK=/usr/local/bin/my-hook
```

`my-hook` reads plaintext on stdin and writes plaintext to stdout — it never
sees the ciphertext. See `../../examples/echo/README.md` for the contract.

## Algorithm choice

Default is AES-256-CBC with PBKDF2. Override per service via
`Environment=AES_ALGORITHM=128|192|256`. The wrapper rejects anything else.

## Security caveats

- **CBC is not authenticated.** A network attacker who can flip ciphertext can
  cause the hook to receive garbage plaintext; padding validation catches most
  but not all tampering. `openssl enc` does not provide an AEAD mode that is
  usable from a single shell pipeline (its GCM support does not emit/validate
  the tag). If you need authenticated encryption, use [`../tls/`](../tls/README.md)
  instead, or layer HMAC on top of CBC in your client and hook.
- **No replay protection.** Anyone with the key can replay an old request.
  Have the hook reject duplicates if this matters.
- **PBKDF2 with the default iteration count** (10 000) protects the
  passphrase against weak-key brute-force. Override with `-iter N` on both
  ends if you want to raise the bar — they must match.

## Verify without installing

```sh
mkdir -p /tmp/creds && printf 'my-shared-secret' >/tmp/creds/AES_SECRET

systemd-socket-activate -l 9000 --inetd \
  -E HOOK=$PWD/examples/echo/echo.sh \
  -E CREDENTIALS_DIRECTORY=/tmp/creds \
  $PWD/methods/aes/aes.sh
```

In another shell, run the client one-liner above against `localhost 9000`.
You should get your payload echoed back through the encryption round-trip.
