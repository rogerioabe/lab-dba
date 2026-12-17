# PostgreSQL 18 HA Lab — Patroni, etcd and HAProxy as code with Ansible

A reproducible 3-node PostgreSQL 18 cluster that rebuilds from scratch with one command,
plus hands-on labs on backup, PITR with pgBackRest, and replication.

## Highlights

- **One-command rebuild:** `ansible-playbook playbooks/site.yml` builds etcd, Patroni and HAProxy
  from empty VMs and validates the result (1 leader + 2 streaming replicas, routing on 5000/5001).
- **Idempotent by design:** the build and configuration playbooks report `changed=0` on a second run.
- **Secrets handled properly:** passwords live only in Ansible Vault, behind plain aliases,
  and are rotated by a playbook without restarting PostgreSQL or changing the leader.
- **Databases, users and privileges as code** with `community.postgresql`, including
  default privileges so that new tables are readable without another run.
- **Linted and pinned:** the Ansible project passes `ansible-lint` with the `production`
  profile, shared tasks live in a `pgdg_repo` role used through role dependencies, and
  collection versions are pinned in `requirements.yml`.
- **Rolling patch:** patched the cluster to PostgreSQL 18.6 node by node (replicas first,
  then a Patroni switchover), with writes paused only during the switchover.
- **Failure drills:** automatic failover, switchover, replica rejoin with pg_rewind,
  and point-in-time recovery after an accidental DROP.
- **Secure RAG on PostgreSQL:** pgvector, hybrid search and a local LLM, with tenant isolation
  enforced by row-level security, TLS verify-full, least privilege and pgaudit, proven by
  automated isolation tests on the primary and the read replica.
- **Oracle to PostgreSQL migration:** a legacy Oracle schema assessed with Ora2Pg (level B-5) and its
  structure converted to PostgreSQL 18, with every check matching on both sides, including `SUM(cost)` to the cent.
  (level B-5), with the risks the cost report misses and a written go / no-go recommendation.

## Coming from Oracle

| Oracle | PostgreSQL in this lab |
| ------ | ---------------------- |
| Data Guard + Fast-Start Failover | Streaming replication + Patroni + etcd |
| Observer | etcd quorum (3 nodes) |
| SCAN listener / service | HAProxy (5000 = primary, 5001 = replicas) |
| RMAN + archived redo | pgBackRest + WAL archiving |
| Flashback / point-in-time recovery | PITR with recovery_target_time |
| Undo tablespace | MVCC row versions + VACUUM |

## Architecture

```mermaid
flowchart LR
    client["Clients / psql"] --> haproxy["HAProxy on ctl<br/>5000 = primary<br/>5001 = replicas"]
    subgraph cluster["PostgreSQL 18 + Patroni + etcd"]
        db1[("db1")]
        db2[("db2")]
        db3[("db3")]
    end
    haproxy --> db1
    haproxy --> db2
    haproxy --> db3
    ansible["ctl: Ansible control node"] -. SSH .-> cluster
```

| VM  | IP            | Role                                                   |
| --- | ------------- | ------------------------------------------------------ |
| db1 | 192.168.56.11 | PostgreSQL 18 + Patroni + etcd                         |
| db2 | 192.168.56.12 | PostgreSQL 18 + Patroni + etcd                         |
| db3 | 192.168.56.13 | PostgreSQL 18 + Patroni + etcd                         |
| ctl | 192.168.56.10 | Ansible control node, HAProxy, psql client             |
| ai  | 192.168.56.20 | Standalone AI lab: PostgreSQL 18, pgvector, Ollama (runs with the cluster off) |
| ai2 | 192.168.56.21 | Read replica of ai (PostgreSQL 18 streaming replication) |
| ora | 192.168.56.30 | Oracle AI Database 26ai Free in a podman container + Ora2Pg: source of the Oracle to PostgreSQL migration |


## Skills shown

- PostgreSQL 18 administration: architecture, roles and privileges, configuration and tuning
- MVCC, VACUUM, bloat and transaction ID wraparound
- Backup and recovery: pg_dump, pg_basebackup, pgBackRest, point-in-time recovery
- Physical and logical replication, failover and switchover
- High availability with Patroni, etcd and HAProxy
- Infrastructure as code with Ansible: roles, templates, handlers, Ansible Vault,
  `community.postgresql`, idempotent playbooks, rolling patching with `serial: 1`
- Oracle to PostgreSQL migration: assessment and schema conversion with Ora2Pg, type mapping decided from the data, identity columns, post-conversion validation

## Repository map

| Folder | Content |
| ------ | ------- |
| [`infra/`](infra/) | Vagrant definition of the 4 VMs and Windows helper scripts |
| [`postgresql/01-architecture`](postgresql/01-architecture/) | Processes, memory, files |
| [`postgresql/02-role-schemas_tablespace`](postgresql/02-role-schemas_tablespace/) | Roles, schemas, grants, tablespaces |
| [`postgresql/03-mvcc-vacuum`](postgresql/03-mvcc-vacuum/) | MVCC, VACUUM, bloat |
| [`postgresql/04-settings-parameters`](postgresql/04-settings-parameters/) | Configuration and memory tuning with pgbench |
| [`postgresql/05-backup`](postgresql/05-backup/) | Logical and physical backup |
| [`postgresql/06-restore-pitr`](postgresql/06-restore-pitr/) | Restore, PITR, pgBackRest |
| [`postgresql/07-replication`](postgresql/07-replication/) | Streaming replication, slots, failover |
| [`postgresql/08-logical-replica-patroni`](postgresql/08-logical-replica-patroni/) | Logical replication, Patroni |
| [`postgresql/09-planner-indexes`](postgresql/09-planner-indexes/) | Planner, EXPLAIN ANALYZE, index types, statistics: 5 slow queries fixed |
| [`postgresql/10-monitoring`](postgresql/10-monitoring/) | pg_stat_statements, auto_explain, wait events, lock incidents (row, DDL queue, deadlock); [privilege audit](postgresql/10-monitoring/privilege-audit/) reports across clusters (superusers, per-database privileges) |
| [`postgresql/11-security`](postgresql/11-security) | TLS, pg_hba, least privilege, RLS on vectors, pgaudit, gitleaks |
| [`python/01-healthcheck`](python/01-healthcheck/) | PostgreSQL health check in Python (psycopg 3) with monitoring exit codes |
| [`ai/01-embeddings`](ai/01-embeddings/) | Embeddings with a local model (Ollama) and semantic search in plain SQL |
| [`ai/02-pgvector`](ai/02-pgvector/) | pgvector: vector types, distance operators, migration from float8[], exact search |
| [`ai/03-vector-indexes`](ai/03-vector-indexes/) | HNSW vs IVFFlat on 100k vectors: recall, latency, filters, halfvec |
| [`ai/04-embedding-pipeline`](ai/04-embedding-pipeline)| trigger + queue + worker (SKIP LOCKED) keeping embeddings in sync |
| [`ai/05-rag-hybrid`](ai/05-rag-hybrid/) | RAG: chunking, hybrid search (pgvector + full-text, RRF) and a local LLM that cites its sources |
| [`ai/06-vector-ops`](ai/06-vector-ops/) | Read replica on ai2, vector sizing, embedding bloat, RLS for the RAG agent + isolation test |
| [`ai/07-phase-review`](ai/07-phase-review/) | One-command health check of the whole Secure RAG stack |
| [`terraform/00-state`](terraform/00-state/) | S3 bucket for remote state: versioning, encryption, public access blocked, TLS only, native lock file, `prevent_destroy` |
| [`terraform/01-first-vpc`](terraform/01-first-vpc/) | First VPC with Terraform: workflow, plan symbols, drift, no access keys |
| [`terraform/02-db-foundation`](terraform/02-db-foundation/) | Private database platform on AWS: network in two AZs, KMS, Secrets Manager with a write-only password, RDS PostgreSQL 18 (SSM tunnel, IAM auth, PITR as code), Aurora Serverless v2 (failover tested), alarms, RDS events, log export, Enhanced Monitoring, Database Insights |
| [`terraform/03-advanced`](terraform/03-advanced/) | Team-ready Terraform: state in S3 with locking, a local module with `moved`, `import` and `removed` blocks, workspaces, Ansible dynamic inventory from EC2 tags |
| [`migration/01-assessment`](migration/01-assessment/) | Oracle to PostgreSQL assessment of a legacy helpdesk schema: Ora2Pg type mapping and cost report (B-5), findings and recommendation |
| [`migration/02-schema`](migration/02-schema/) | Schema conversion with Ora2Pg: type fixes decided from the data, identity instead of sequence + trigger, load order, views, and an Oracle vs PostgreSQL comparison that matches to the cent |
| [`.github/workflows`](.github/workflows/) | CI on every Terraform change: `fmt`, `validate` (no cloud credentials), checkov report, gitleaks on the full history |
| [`ansible/`](ansible/) | The whole cluster as code: see its [README](ansible/README.md) |
| [`ansible/roles/`](ansible/roles/) | `pgdg_repo`, `common`, `etcd`, `patroni_cluster`, `haproxy`, `pg_client`, `ai_node`, `ollama` |
| [`ansible/playbooks/`](ansible/playbooks/) | `site.yml` (build and validate), `db_objects.yml` (databases, users, privileges), `rolling_patch.yml` (rolling patch with switchover), `rotate_passwords.yml` (password rotation, Patroni reload only), `ai.yml` (AI node), `ai_replica.yml` (AI read replica), `ai_access.yml` (firewall + pg_hba.conf for ai and ai2) |
| [`ansible/inventory/`](ansible/inventory/) | Hosts, groups, `vars.yml` and the encrypted `vault.yml` |

## How to reproduce

```bash
# On the host (VirtualBox + Vagrant)
cd infra
vagrant up

# On ctl
vagrant ssh ctl
cd ~/lab-dba/ansible
ansible-galaxy collection install -r requirements.yml
echo 'your-vault-password' > ~/.vault_pass && chmod 0600 ~/.vault_pass
ansible-playbook playbooks/site.yml          # etcd + Patroni + HAProxy + validation
ansible-playbook playbooks/db_objects.yml    # databases, users and privileges
ansible-playbook playbooks/rolling_patch.yml # day-2: rolling minor-version patch
ansible-playbook playbooks/rotate_passwords.yml # day-2: rotate postgres and replication passwords
```

## Roadmap

- Oracle to PostgreSQL migration, after the assessment: schema and PL/SQL conversion, behavior tests, AWS DMS with CDC, validation and cutover, feeding the Secure RAG platform
- Recovery testing of vector data: restore and validate pgvector data and indexes after PITR
- Recovery validation tool, first public version: automated checks that a backup can actually be restored and the data is usable
- Ansible: add ansible-lint to CI, next to the existing Terraform checks
- Ansible configuring EC2 through Session Manager (`amazon.aws.aws_ssm`), from the dynamic inventory
- PostgreSQL on Kubernetes with CloudNativePG

