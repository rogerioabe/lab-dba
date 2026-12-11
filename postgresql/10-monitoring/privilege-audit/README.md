# Privilege audit

Read-only SQL reports that find logins with more power than they should have, across every database of a cluster and across many clusters.

| File | What it does |
| --- | --- |
| `check_superusers.sql` | Logins with superuser power: the `SUPERUSER` attribute, membership in a superuser role, or in `pg_execute_server_program` / `pg_write_server_files` / `pg_read_server_files` |
| `check_privileges.sql` | Every non-superuser login and its privileges in every database, summarized per schema (`SELECT all(12)`, `INSERT 3/12`, owners, `CREATE`, default privileges) |
| `check_lec_privileges.sql` | Roles named `*_lec`, meant to be read-only, that can write: memberships, write grants per schema, `CREATE` on schemas, default privileges |
| `build_html_report.sh` | Joins the rows of many clusters into one HTML page with filters on cluster, database and username |

## Usage

Run the SQL once per cluster, appending to one file, then build the page:

```bash
psql -X -f check_privileges.sql >> privileges_rows.txt      # repeat for each cluster
./build_html_report.sh "Database privileges" "Privileges" privileges_rows.txt > privileges_report.html

psql -X -f check_superusers.sql >> superusers_rows.txt      # repeat for each cluster
./build_html_report.sh "Superuser logins" "Superuser condition" superusers_rows.txt > superusers_report.html
```

The scripts discover the databases themselves: they write a temporary psql script (`\o`) that `\connect`s to each database and run it (`\i`). They need psql, a user that can connect to every database without a password prompt, and a writable `/tmp`. Databases the user cannot connect to are listed as not checked.

Generated files (`*_rows.txt`, `*_report.html`) are ignored by Git: they hold real names.
