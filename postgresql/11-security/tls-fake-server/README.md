# TLS fake server: why `sslmode=require` is not enough

A minimal fake PostgreSQL server that accepts TLS with any self-signed
certificate, asks the client for a cleartext password and prints it.
Used in the article "sslmode=require Will Hand Your Password to Any Server That Asks".

Run only against your own machines, with test passwords.

## Files

| File | Purpose |
| --- | --- |
| `fake_pg.py` | the fake server (port 5433 by default) |
| `test_fake_server.sh` | runs 7 client settings against it and reports which ones leak the password |

## Run

```bash
openssl req -new -x509 -days 30 -nodes -subj "/CN=pg.lab.local" -keyout fake.key -out fake.crt
./test_fake_server.sh
```

## Result (libpq client on ctl)

| Client settings | Password leaked |
| --- | --- |
| default (`prefer`) | yes |
| `sslmode=require` | yes |
| `sslmode=require` + `~/.postgresql/root.crt` present | no (behaves like `verify-ca`) |
| `sslmode=verify-full`, no CA file | no |
| `sslmode=verify-full` + `sslrootcert` | no |
| `sslmode=require` + `require_auth=scram-sha-256` | no |
| `sslmode=require` + `channel_binding=require` | no |

Fix: `sslmode=verify-full` with an explicit `sslrootcert`, plus `require_auth=scram-sha-256` or `channel_binding=require`.
