# examples/journal

Fire-and-forget hook. Logs every input line to stderr (which systemd routes to
the journal) and writes nothing to stdout.

## Wiring

Set `HOOK=/usr/local/libexec/systemd-webhook/examples/journal/journal.sh` in a
`systemctl edit <method>@.service` drop-in.

## What the client sees

- **plain**: an empty response (connection closes after the hook exits).
- **aes**: roughly 32 bytes of "empty" ciphertext (just the `Salted__` magic +
  salt + one padded zero-length block). Decrypts to an empty string.
- **tls**: the TLS session closes cleanly with no application data.

So the client gets a definitive "delivered" signal (clean close) without any
response payload.

## Inspect the journal

```sh
journalctl -u 'aes@*' -n 50 --no-pager
```

Per-connection service instances log under names like `aes@9000-2-3.service`;
the wildcard catches them all.
