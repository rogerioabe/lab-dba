#!/usr/bin/env bash
# Runs the client settings from the article against fake_pg.py and shows,
# for each one, the error psql printed and whether the password leaked.
# Exit code 0 = every result matched the expected one.
set -u
cd "$(dirname "$0")"

PORT=5433
export PGPASSWORD='fake-password-123'      # never use a real password here
unset PGSSLMODE PGSSLROOTCERT PGREQUIREAUTH PGCHANNELBINDING PGSERVICE

work=$(mktemp -d)
python3 fake_pg.py "$PORT" > "$work/fake.log" 2>&1 &
fake_pid=$!
trap 'kill $fake_pid 2>/dev/null; rm -rf "$work"' EXIT
sleep 1

# a CA that did NOT sign the fake certificate (plays the role of your real CA)
openssl req -new -x509 -days 1 -nodes -subj "/CN=lab-ca" \
  -keyout "$work/ca.key" -out "$work/ca.crt" 2>/dev/null

# two client "home directories": one clean, one with ~/.postgresql/root.crt
mkdir -p "$work/clean" "$work/rootcrt/.postgresql"
cp "$work/ca.crt" "$work/rootcrt/.postgresql/root.crt"

base="host=127.0.0.1 port=$PORT dbname=aidb user=acme_app"
fail=0

check() {   # $1 label  $2 client home  $3 extra settings  $4 expected leak (yes/no)
  before=$(grep -c "password=" "$work/fake.log")
  err=$(HOME="$2" psql -X "$base $3" -c "SELECT 1" 2>&1 | head -1 | sed 's/.*failed: //')
  sleep 0.3
  after=$(grep -c "password=" "$work/fake.log")
  if [ "$after" -gt "$before" ]; then leak=yes; else leak=no; fi
  if [ "$leak" = "$4" ]; then status=ok; else status=UNEXPECTED; fail=1; fi
  printf '%-11s leak=%-3s  %-45s %s\n' "$status" "$leak" "$1" "$err"
}

check "default (prefer)"                    "$work/clean"   ""                                              yes
check "require"                             "$work/clean"   "sslmode=require"                               yes
check "require + root.crt in home"          "$work/rootcrt" "sslmode=require"                               no
check "verify-full, no CA file"             "$work/clean"   "sslmode=verify-full"                           no
check "verify-full + sslrootcert"           "$work/clean"   "sslmode=verify-full sslrootcert=$work/ca.crt"  no
check "require + require_auth=scram-sha-256" "$work/clean"  "sslmode=require require_auth=scram-sha-256"    no
check "require + channel_binding=require"   "$work/clean"   "sslmode=require channel_binding=require"       no

echo
echo "fake server log:"
cat "$work/fake.log"
exit $fail
