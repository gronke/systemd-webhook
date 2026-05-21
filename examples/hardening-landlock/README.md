# examples/hardening-landlock

Documentation-only example. Shows how to tighten a method's per-connection
service with sandboxing directives, including Linux Landlock LSM.

The method `@.service` files in this repo ship a baseline of hardening
(`NoNewPrivileges`, `PrivateTmp`, `ProtectSystem`, `ProtectHome`,
`RestrictAddressFamilies`). This example layers on additional restrictions
without modifying the upstream units — via a `systemctl edit` drop-in.

## Apply

```sh
sudo systemctl edit aes@.service
```

Paste the following:

```ini
[Service]
# Drop kernel capabilities the hook does not need.
CapabilityBoundingSet=
AmbientCapabilities=

# Limit which syscall groups the hook can issue. The @system-service group
# is a sensible default for shell-style hooks; add or remove based on what
# the hook actually does.
SystemCallFilter=@system-service
SystemCallErrorNumber=EPERM
SystemCallArchitectures=native

# Disallow new namespaces — useful unless the hook itself runs containers.
RestrictNamespaces=yes

# Hardening directives that are cheap and broadly compatible.
LockPersonality=yes
MemoryDenyWriteExecute=yes
RestrictRealtime=yes
RestrictSUIDSGID=yes

# Allow only the paths the hook actually reads/writes. Everything else is
# read-only or invisible. Tune to your hook's needs.
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectKernelLogs=yes
ProtectControlGroups=yes
ProtectClock=yes
ProtectHostname=yes
ProtectProc=invisible
ProcSubset=pid

# Filesystem allowlist: deny everything, then re-allow specific paths.
# (For the echo / journal hooks, the empty allowlist below is sufficient
# because they touch no files.)
TemporaryFileSystem=/:ro
BindReadOnlyPaths=/usr /etc /lib /lib64
BindPaths=/run
```

Save and `systemctl daemon-reload`. The next request will run inside the
tightened sandbox.

## What about Landlock proper?

systemd exposes Landlock via the directives above (specifically the
filesystem-related ones — under the hood several of them install Landlock
rules in addition to mount-namespace tricks). For finer-grained Landlock
control (`ABI v3+` path-class restrictions, per-syscall mode), you would
write a small wrapper that calls `landlock_create_ruleset(2)` and
`landlock_restrict_self(2)` before exec'ing the hook. That is out of scope
for v1 of this project — but the systemd directives above cover the
common cases.

## Verify the sandbox is active

```sh
systemd-analyze security 'aes@.service'
```

You should see a notably better exposure score after the drop-in than before.
Anything you don't recognise in the report has a one-line explanation in
`systemd.exec(5)`.

## Test that the hook still works

```sh
journalctl -u 'aes@*' -f
```

In another shell, send a request through the AES method (see
[../../methods/aes/README.md](../../methods/aes/README.md)). If the hook
fails because the sandbox is too tight, the per-connection service journal
will show the syscall or path that was denied — relax the offending
directive and retry.
