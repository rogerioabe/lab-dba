# Migration assessment — legacy helpdesk (Oracle → PostgreSQL)

## Scope

Schema `HELPDESK` on Oracle AI Database 26ai Free, release 23.26.4.0.0 (PDB `FREEPDB1`).
Target: PostgreSQL 18. Assessment tool: Ora2Pg v25.0 (`SHOW_REPORT --estimate_cost`, `SHOW_COLUMN`).

## Inventory

| Item | Value |
| --- | --- |
| Schema size | 1.69 MB |
| Tables | 7 (+ 1 global temporary table) |
| Indexes | 10 (2 explicit b-tree; 8 created by primary keys and unique constraints) |
| Views | 2 |
| Sequences / triggers | 3 / 2 (triggers only fill IDs from sequences) |
| Packages | 1 (`helpdesk_api`, 5 procedures and functions, 2,018 bytes) |
| Scheduler jobs | 1 (`SLA_REPORT_JOB`, disabled) |
| Database links / synonyms | 0 / 0 |
| Invalid objects | 0 |
| Character set | AL32UTF8 (Oracle Database Free default; confirm with `SHOW_ENCODING`) |
| Data | 200 tickets, 200 comments, 266 audit rows, 3 customers, 5 categories, 2 agents, 3 articles |

Note: the report shows 1 row per table because it reads optimizer statistics, which were never gathered
after the load. Run `DBMS_STATS.GATHER_SCHEMA_STATS('HELPDESK')` before relying on row counts.

## Findings

| Oracle feature | Where | PostgreSQL approach | Report cost |
| --- | --- | --- | --- |
| Global temporary table | `tmp_sla_report`, used by `build_sla_report` | Temporary table created per session, or the pgtt extension; rewrite the procedure | 10.0 |
| Autonomous transaction | `helpdesk_api.log_action` (audit log survives a rollback) | No native equivalent: dblink or pg_background, or redesign the audit | 3.0 |
| Package state | `g_calls` in `helpdesk_api` (session-level counter) | No package variables: custom setting (`set_config`) or a session table | included in package |
| Package | `helpdesk_api` | Schema `helpdesk_api` with one function per routine | 22.4 total |
| `RAISE_APPLICATION_ERROR` | `close_ticket` (`ORA-20001`) | `RAISE EXCEPTION` with a SQLSTATE; the application error handling must change | included in package |
| `DATE` arithmetic | `hours_open`: `(closed_at - opened_at) * 24` | `timestamp - timestamp` returns an interval; use `extract(epoch from ...) / 3600` | included in package |
| `SYSDATE` | defaults, `close_ticket`, `hours_open` | `now()` is the transaction start; `clock_timestamp()` is the wall clock | not flagged |
| Sequence + trigger for IDs | `tickets_bi`, `ticket_comments_bi` | `identity` columns; drop both triggers | 8.0 (triggers) + 1.0 (sequences) |
| `CONNECT BY` | `v_category_tree` | `WITH RECURSIVE` | 1.2 |
| Outer join `(+)` and `DECODE` | `v_ticket_overview` | `LEFT JOIN` and `CASE` | not detailed |
| `DBMS_SCHEDULER` job | `SLA_REPORT_JOB` | pg_cron or an external scheduler; not exported by Ora2Pg | 2.0 |
| `NUMBER` without precision | `tickets.sla_hours`, `tickets.cost` | Ora2Pg proposes `bigint` for both: `cost` holds cents and must be `numeric(10,2)`; `sla_hours` as `integer` | not flagged |
| `CLOB` | `tickets.description`, `kb_articles.body` | `text` | — |

## Risks the report does not measure

- **Empty string is NULL in Oracle and not in PostgreSQL.** 20 comments were inserted with `''` and are stored as NULL.
  Any application code that writes `''` and later tests `IS NULL` will behave differently.
- **The autonomous transaction is underestimated.** The report gives `log_action` 3 units, the same as a simple
  procedure, but it is the only routine whose behavior (commit independent of the caller) has no direct equivalent.
- **Time semantics.** `DATE` keeps the time; `SYSDATE` and `now()` return different moments inside a long transaction.
- **Type choice for `NUMBER` without precision.** A wrong mapping can truncate money values without any load error.
- **Application side.** SQL embedded in the application and the handling of `ORA-20001` are outside the report.

## Effort

| Item | Estimate |
| --- | --- |
| Ora2Pg, 5-minute unit | 47.9 units ≈ 4 hours (reported as about 1 person-day) |
| Ora2Pg, 10-minute unit (first migration) | 47.9 units ≈ 8 hours (about 1 person-day) |
| Migration level | B-5: code rewrite, low person-days cost, stored code that needs rewriting |
| Realistic total, including what the report excludes | 3 to 5 person-days |

Breakdown of the realistic total: schema and code conversion (1 to 2 days), behavior tests comparing Oracle and
PostgreSQL results (1 to 2 days), data load and validation with counts and checksums (0.5 to 1 day),
cutover and rollback rehearsal (0.5 day). Not included: application code changes.

## Recommendation

**Go.** The schema is small and has no database links, synonyms or invalid objects. The effort is in three
places: the global temporary table, the autonomous transaction in the audit log, and the behavior differences
(empty string, `DATE`, `NUMBER`). Each one gets a test before the cutover.

- **Target:** PostgreSQL 18.
- **Conversion:** Ora2Pg for the schema, then manual review of `helpdesk_api`, the views and the type mapping.
- **Data:** the volume allows a full load with a short downtime. AWS DMS with full load plus CDC will be used
  anyway, to rehearse the method that a production-size database would need.
