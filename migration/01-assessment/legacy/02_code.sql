-- Legacy helpdesk code (Oracle). Run as SYSTEM in FREEPDB1.
ALTER SESSION SET CURRENT_SCHEMA = HELPDESK;

CREATE OR REPLACE PACKAGE helpdesk_api AS
  PROCEDURE open_ticket (p_customer_id IN  NUMBER,
                         p_subject     IN  VARCHAR2,
                         p_description IN  CLOB,
                         p_category_id IN  NUMBER,
                         p_ticket_id   OUT NUMBER);
  PROCEDURE close_ticket (p_ticket_id IN NUMBER);
  FUNCTION  hours_open (p_ticket_id IN NUMBER) RETURN NUMBER;
  PROCEDURE build_sla_report;
END helpdesk_api;
/

CREATE OR REPLACE PACKAGE BODY helpdesk_api AS
  g_calls NUMBER := 0;  -- package state: lives for the whole session

  PROCEDURE log_action (p_action IN VARCHAR2, p_details IN VARCHAR2) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
  BEGIN
    INSERT INTO audit_log (log_id, action, details)
    VALUES (audit_seq.NEXTVAL, p_action, p_details);
    COMMIT;  -- commits only the log, even if the caller rolls back
  END log_action;

  PROCEDURE open_ticket (p_customer_id IN  NUMBER,
                         p_subject     IN  VARCHAR2,
                         p_description IN  CLOB,
                         p_category_id IN  NUMBER,
                         p_ticket_id   OUT NUMBER) IS
  BEGIN
    INSERT INTO tickets (customer_id, category_id, subject, description)
    VALUES (p_customer_id, p_category_id, p_subject, p_description)
    RETURNING ticket_id INTO p_ticket_id;
    g_calls := g_calls + 1;
    log_action('OPEN', 'ticket ' || p_ticket_id || ' call ' || g_calls);
  END open_ticket;

  PROCEDURE close_ticket (p_ticket_id IN NUMBER) IS
  BEGIN
    UPDATE tickets
       SET status = 'CLOSED', closed_at = SYSDATE
     WHERE ticket_id = p_ticket_id
       AND status <> 'CLOSED';
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20001, 'Ticket not found or already closed');
    END IF;
    log_action('CLOSE', 'ticket ' || p_ticket_id);
  END close_ticket;

  FUNCTION hours_open (p_ticket_id IN NUMBER) RETURN NUMBER IS
    v_hours NUMBER;
  BEGIN
    SELECT ROUND((NVL(closed_at, SYSDATE) - opened_at) * 24, 1)
      INTO v_hours
      FROM tickets
     WHERE ticket_id = p_ticket_id;
    RETURN v_hours;
  END hours_open;

  PROCEDURE build_sla_report IS
  BEGIN
    DELETE FROM tmp_sla_report;
    INSERT INTO tmp_sla_report (ticket_id, hours_open, breached)
    SELECT ticket_id,
           hours_open(ticket_id),
           CASE WHEN hours_open(ticket_id) > NVL(sla_hours, 48) THEN 'Y' ELSE 'N' END
      FROM tickets
     WHERE status <> 'CLOSED';
  END build_sla_report;
END helpdesk_api;
/

CREATE OR REPLACE VIEW v_ticket_overview AS
SELECT t.ticket_id,
       c.name AS customer,
       a.full_name AS agent,
       DECODE(t.priority, 1, 'HIGH', 2, 'MEDIUM', 'LOW') AS priority_label,
       t.status
  FROM tickets t, customers c, agents a
 WHERE t.customer_id = c.customer_id
   AND t.agent_id = a.agent_id (+);

CREATE OR REPLACE VIEW v_category_tree AS
SELECT category_id,
       LPAD(' ', 2 * (LEVEL - 1)) || name AS name_path,
       LEVEL AS lvl
  FROM categories
 START WITH parent_id IS NULL
CONNECT BY PRIOR category_id = parent_id;

BEGIN
  DBMS_SCHEDULER.CREATE_JOB(
    job_name        => 'HELPDESK.SLA_REPORT_JOB',
    job_type        => 'PLSQL_BLOCK',
    job_action      => 'BEGIN helpdesk.helpdesk_api.build_sla_report; END;',
    repeat_interval => 'FREQ=HOURLY',
    enabled         => FALSE);
END;
/
