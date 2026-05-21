# examples/echo

Reflector hook. Reads stdin, writes the same bytes to stdout. Use it to verify
that any method round-trips correctly.

## The hook contract (shared by every example)

- **stdin**: plaintext request bytes (already decoded by the method).
- **stdout**: plaintext response bytes (the method will encode before sending).
- **stderr**: free-form diagnostics; lands in the journal under the
  per-connection service instance (`<method>@<peer>.service`).
- **exit 0**: success. Non-zero exits propagate up; the method exits with the
  same status and the client sees a closed connection, possibly with truncated
  ciphertext.

The hook is transport-agnostic — it never sees the AES/TLS wire format. That is
the method's job.

## Wire it through any method

The method's `@.service` ships a default `Environment=HOOK=` pointing at this
file. Override it with a drop-in:

```sh
sudo systemctl edit aes@.service
```

```ini
[Service]
Environment=HOOK=/usr/local/libexec/systemd-webhook/examples/echo/echo.sh
```

Then `sudo systemctl restart aes@<port>.socket` (or just send a new request —
templated services start fresh per connection).
