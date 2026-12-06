# Runbook: TLS check for PostgreSQL

Run the steps in order: server first, then the clients, then the tests that must fail.
Paths are for the lab (PostgreSQL 18 on Rocky, `PGDATA=/var/lib/pgsql/18/data`, primary `ai` 192.168.56.20, replica `ai2` 192.168.56.21).
SQL runs as `postgres` on the node being checked: `sudo -u postgres psql -X`.

## 1. Server: is TLS on, and with which files?

```sql
SELECT name, setting FROM pg_settings
WHERE name IN ('ssl', 'ssl_cert_file', 'ssl_key_file', 'ssl_ca_file',
               'ssl_min_protocol_version', 'password_encryption');
```

Expected: `ssl = on`, `ssl_min_protocol_version = TLSv1.2` or higher, `password_encryption = scram-sha-256`.

## 2. Certificate: name, expiry, and the key that goes with it

```bash
cd /var/lib/pgsql/18/data
sudo -u postgres openssl x509 -in server.crt -noout -subject -enddate -ext subjectAltName
sudo -u postgres openssl x509 -in server.crt -noout -checkend 2592000 && echo "valid for 30+ days"
sudo -u postgres openssl x509 -in server.crt -noout -pubkey | sha256sum
sudo -u postgres openssl pkey -in server.key -pubout | sha256sum
sudo ls -l server.key
```

Expected:
- the SAN lists **every** name and IP clients use, including the ones that move in a failover;
- `valid for 30+ days` (otherwise, plan the renewal now);
- the two `sha256sum` lines are identical (the key belongs to the certificate);
- `server.key` is owned by `postgres` with mode `0600`.

## 3. The door: `pg_hba.conf` accepts the network only over TLS

```sql
SELECT line_number, type, database, user_name, address, auth_method, error
FROM pg_hba_file_rules ORDER BY line_number;

-- lines that accept a network connection without TLS (must return 0 rows)
SELECT line_number, type, database, user_name, address, auth_method
FROM pg_hba_file_rules
WHERE type IN ('host', 'hostnossl') AND auth_method <> 'reject';
```

Expected: no `error`; every network rule is `hostssl` + `scram-sha-256`, followed by a `host ... reject`.
On a replica, also compare the file with the primary: `md5sum /var/lib/pgsql/18/data/pg_hba.conf` on both nodes.

## 4. What the network actually sees

From another host (the client), ask the server for its certificate the way libpq does:

```bash
openssl s_client -connect 192.168.56.20:5432 -starttls postgres </dev/null 2>/dev/null \
  | openssl x509 -noout -subject -enddate -ext subjectAltName
```

Expected: the same certificate as step 2. A different one means a proxy, a load balancer or another host answering on that address.

## 5. Live sessions: is anyone connected without TLS?

```sql
SELECT a.usename, a.client_addr, a.application_name, s.ssl, s.version
FROM pg_stat_ssl s JOIN pg_stat_activity a USING (pid)
WHERE a.backend_type = 'client backend' AND a.client_addr IS NOT NULL
ORDER BY s.ssl, a.usename;
```

Expected: `ssl = t` and `TLSv1.3` (or `TLSv1.2`) on every row. Local socket sessions have no `client_addr` and are excluded.

On the primary, the replication connections:

```sql
SELECT r.application_name, r.client_addr, s.ssl, s.version
FROM pg_stat_replication r JOIN pg_stat_ssl s USING (pid);
```

## 6. Clients: what do they ask for?

On each client host:

```bash
grep -n -E "^\[|sslmode|sslrootcert|require_auth|channel_binding" ~/.pg_service.conf
env | grep -E "^PG(SSLMODE|SSLROOTCERT|REQUIREAUTH|CHANNELBINDING)="
ls -l ~/.postgresql/root.crt
```

On the replica, the replica is the client:

```bash
sudo -u postgres psql -X -Atc "SHOW primary_conninfo"
```

Expected:
- every service and the `primary_conninfo` say `sslmode=verify-full`;
- nothing says `require`, `prefer` or `allow`, and no `PGSSLMODE` overrides it;
- the CA file is explicit (`sslrootcert=`) or you know which `root.crt` is used. **Warning:** if `~/.postgresql/root.crt` exists, `sslmode=require` quietly behaves like `verify-ca`; never rely on it;
- on libpq 16+, `require_auth=scram-sha-256` or `channel_binding=require` is set.

## 7. Positive test: the right server is accepted

```bash
psql -X "service=aidb_acme" -Atc \
  "SELECT current_user, ssl, version FROM pg_stat_ssl WHERE pid = pg_backend_pid()"
```

Expected: `acme_app|t|TLSv1.3`.

## 8. Negative tests: what must fail

```bash
# no TLS: refused by pg_hba
psql -X "host=192.168.56.20 dbname=aidb user=acme_app sslmode=disable" -c "SELECT 1"
# expected: no pg_hba.conf entry ... no encryption

# a name that is not in the certificate: refused by verify-full
psql -X "host=ai.wrong.name dbname=aidb user=acme_app sslmode=verify-full hostaddr=192.168.56.20" -c "SELECT 1"
# expected: server certificate for "..." does not match host name "ai.wrong.name"

# a fake server: only prefer and require may leak
cd ~/lab-dba/postgresql/11-security/tls-fake-server && ./test_fake_server.sh
# expected: 7 lines "ok", exit 0
```

## 9. After a certificate renewal

1. Copy the new `server.crt` and `server.key` to `PGDATA` (owner `postgres`, key `0600`) on **every** node.
2. `SELECT pg_reload_conf();` (no restart needed).
3. Repeat steps 2, 4 and 7. Existing sessions keep the old certificate until they reconnect.
4. If the CA changed, update `root.crt` / `sslrootcert` on every client **before** the server switch, or the `verify-full` clients will be refused.

## Incidents

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `certificate verify failed` | the client trusts another CA, or the CA file is missing | update `sslrootcert` / `root.crt` on the client |
| `server certificate for "x" does not match host name "y"` | the client used a name or IP not in the SAN | connect by a listed name, or reissue the certificate with the SAN |
| `root certificate file ... does not exist` | `verify-full` without a CA file | set `sslrootcert`, or `sslrootcert=system` for a public CA |
| `no pg_hba.conf entry ... no encryption` | the client tried without TLS | fix the client's `sslmode`; never relax `pg_hba` |
| `server requested a cleartext password` | `require_auth` blocked a server asking for the wrong method | treat it as a possible fake server; check DNS/IP of the host |
| server doesn't start after renewal | key permissions or key/certificate mismatch | step 2 (mode `0600`, matching `sha256sum`) |
