-- Legacy helpdesk schema (Oracle). Run as SYSTEM in FREEPDB1.
ALTER SESSION SET CURRENT_SCHEMA = HELPDESK;

CREATE TABLE customers (
  customer_id NUMBER(10)    PRIMARY KEY,
  name        VARCHAR2(100) NOT NULL,
  created_at  DATE          DEFAULT SYSDATE NOT NULL
);

CREATE TABLE categories (
  category_id NUMBER(10)   PRIMARY KEY,
  parent_id   NUMBER(10)   REFERENCES categories,
  name        VARCHAR2(60) NOT NULL
);

CREATE TABLE agents (
  agent_id  NUMBER(10)    PRIMARY KEY,
  email     VARCHAR2(120) NOT NULL UNIQUE,
  full_name VARCHAR2(100) NOT NULL
);

CREATE TABLE tickets (
  ticket_id   NUMBER(10)    PRIMARY KEY,
  customer_id NUMBER(10)    NOT NULL REFERENCES customers,
  category_id NUMBER(10)    REFERENCES categories,
  agent_id    NUMBER(10)    REFERENCES agents,
  subject     VARCHAR2(200) NOT NULL,
  description CLOB,
  status      VARCHAR2(10)  DEFAULT 'OPEN' NOT NULL
              CHECK (status IN ('OPEN', 'PENDING', 'CLOSED')),
  priority    NUMBER(1)     DEFAULT 3 NOT NULL,
  opened_at   DATE          DEFAULT SYSDATE NOT NULL,
  closed_at   DATE,
  sla_hours   NUMBER,
  cost        NUMBER
);

CREATE TABLE ticket_comments (
  comment_id NUMBER(10)     PRIMARY KEY,
  ticket_id  NUMBER(10)     NOT NULL REFERENCES tickets ON DELETE CASCADE,
  author     VARCHAR2(120)  NOT NULL,
  body       VARCHAR2(4000),
  created_at DATE           DEFAULT SYSDATE NOT NULL
);

CREATE TABLE kb_articles (
  article_id  NUMBER(10)    PRIMARY KEY,
  category_id NUMBER(10)    REFERENCES categories,
  title       VARCHAR2(200) NOT NULL,
  body        CLOB          NOT NULL,
  updated_at  DATE          DEFAULT SYSDATE NOT NULL
);

CREATE TABLE audit_log (
  log_id    NUMBER(12)     PRIMARY KEY,
  logged_at TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  action    VARCHAR2(30)   NOT NULL,
  details   VARCHAR2(4000)
);

CREATE GLOBAL TEMPORARY TABLE tmp_sla_report (
  ticket_id  NUMBER(10),
  hours_open NUMBER,
  breached   CHAR(1)
) ON COMMIT PRESERVE ROWS;

CREATE INDEX tickets_customer_ix ON tickets (customer_id);
CREATE INDEX tickets_status_ix   ON tickets (status, opened_at);

CREATE SEQUENCE ticket_seq  START WITH 1000;
CREATE SEQUENCE comment_seq START WITH 1;
CREATE SEQUENCE audit_seq   START WITH 1;

CREATE OR REPLACE TRIGGER tickets_bi
  BEFORE INSERT ON tickets FOR EACH ROW
  WHEN (new.ticket_id IS NULL)
BEGIN
  :new.ticket_id := ticket_seq.NEXTVAL;
END;
/

CREATE OR REPLACE TRIGGER ticket_comments_bi
  BEFORE INSERT ON ticket_comments FOR EACH ROW
  WHEN (new.comment_id IS NULL)
BEGIN
  :new.comment_id := comment_seq.NEXTVAL;
END;
/
