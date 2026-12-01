-- 01-replicator.sql: the login the replica uses to stream WAL from the primary
CREATE ROLE replicator LOGIN REPLICATION;
