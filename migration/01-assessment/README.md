# 01 — Migration assessment: Oracle → PostgreSQL

Assesses a legacy Oracle schema before any conversion: inventory, what weighs in a move to PostgreSQL,
and the Ora2Pg cost report. The schema is a multi-customer helpdesk, the source system of the final project.

| Step | File | What it shows |
|---|---|---|
| Source database | [`lab-dba/infra/Vagrantfile`](https://github.com/rogerioabe/lab-dba/blob/main/infra/Vagrantfile) (VM `ora`) | Oracle AI Database 26ai Free (23.26.4) in a podman container; password in a podman secret, listener bound to `127.0.0.1` |
| Legacy schema | `legacy/01_tables.sql` | Tables, `NUMBER` without precision, `DATE`, `CLOB`, a global temporary table, sequence + trigger IDs |
| Legacy code | `legacy/02_code.sql` | Package with session state, autonomous transaction, `CONNECT BY`, `(+)`, `DECODE`, a scheduler job |
| Sample data | `legacy/03_data.sql` | 200 tickets loaded through the package; 20 comments written as `''` (stored as NULL) |
| Least privilege | SQL in the lesson | Schema owner `HELPDESK` with `NO AUTHENTICATION`; assessment user `ORA2PG_RO` reads only the dictionary |
| Ora2Pg config | `ora2pg.conf` | Minimal config, no password (`ORA2PG_PASSWD` set per session with `read -rsp`) |
| Type mapping | `reports/columns.txt` | `SHOW_COLUMN`: the PostgreSQL type proposed for each column |
| Cost report | `reports/report.txt`, `reports/report.html` | `SHOW_REPORT --estimate_cost` with 5-minute and 10-minute units |
| Assessment | `assessment.md` | Inventory, findings, risks the report misses, effort and recommendation |

## Results

- Ora2Pg level **B-5**: 27 objects, 0 invalid, 47.9 migration units ≈ 4 hours (5-minute unit), ≈ 8 hours (10-minute unit).
- Largest costs: package body 22.4, global temporary table 10.0, triggers 8.0.
- The autonomous transaction in `log_action` scored 3 units, the same as a trivial procedure, although it has no
  direct PostgreSQL equivalent: the report measures code volume, not risk.
- Row counts in the report were 1 per table because statistics were never gathered after the load.
- Realistic effort including data validation, behavior tests and cutover: 3 to 5 person-days. Recommendation: go.

## Reproduce

```bash
# on the ora VM, as SYSTEM in FREEPDB1
sqlplus system@//localhost:1521/FREEPDB1 @legacy/01_tables.sql
sqlplus system@//localhost:1521/FREEPDB1 @legacy/02_code.sql
sqlplus system@//localhost:1521/FREEPDB1 @legacy/03_data.sql

# assessment
read -rsp "ora2pg_ro password: " ORA2PG_PASSWD; echo; export ORA2PG_PASSWD
ora2pg -c ora2pg.conf -t SHOW_COLUMN > reports/columns.txt
ora2pg -c ora2pg.conf -t SHOW_REPORT --estimate_cost > reports/report.txt
ora2pg -c ora2pg.conf -t SHOW_REPORT --estimate_cost --cost_unit_value 10 --dump_as_html > reports/report.html
unset ORA2PG_PASSWD
```
