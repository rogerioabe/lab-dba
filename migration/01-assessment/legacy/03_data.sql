-- Sample data for the legacy helpdesk. Run as SYSTEM in FREEPDB1.
ALTER SESSION SET CURRENT_SCHEMA = HELPDESK;

INSERT INTO customers (customer_id, name) VALUES (1, 'Acme');
INSERT INTO customers (customer_id, name) VALUES (2, 'Globex');
INSERT INTO customers (customer_id, name) VALUES (3, 'Initech');

INSERT INTO categories VALUES (1, NULL, 'Database');
INSERT INTO categories VALUES (2, 1,    'Performance');
INSERT INTO categories VALUES (3, 1,    'Backup');
INSERT INTO categories VALUES (4, NULL, 'Network');
INSERT INTO categories VALUES (5, 4,    'VPN');

INSERT INTO agents VALUES (1, 'ana@helpdesk.example',  'Ana Souza');
INSERT INTO agents VALUES (2, 'joao@helpdesk.example', 'Joao Lima');

INSERT INTO kb_articles (article_id, category_id, title, body)
VALUES (1, 2, 'Slow queries after a release', 'Check the execution plan and the statistics first.');
INSERT INTO kb_articles (article_id, category_id, title, body)
VALUES (2, 3, 'Restore a dropped table', 'Use point-in-time recovery to a time before the drop.');
INSERT INTO kb_articles (article_id, category_id, title, body)
VALUES (3, 5, 'VPN disconnects every hour', 'Check the idle timeout on the VPN gateway.');

DECLARE
  v_id NUMBER;
BEGIN
  FOR i IN 1 .. 200 LOOP
    helpdesk_api.open_ticket(
      p_customer_id => MOD(i, 3) + 1,
      p_subject     => 'Ticket ' || i,
      p_description => 'Description of ticket ' || i,
      p_category_id => MOD(i, 5) + 1,
      p_ticket_id   => v_id);

    UPDATE tickets
       SET opened_at = SYSDATE - DBMS_RANDOM.VALUE(0, 30),
           agent_id  = CASE WHEN MOD(i, 4) = 0 THEN NULL ELSE MOD(i, 2) + 1 END,
           sla_hours = CASE WHEN MOD(i, 7) = 0 THEN NULL ELSE 24 END,
           cost      = ROUND(DBMS_RANDOM.VALUE(10, 500), 2)
     WHERE ticket_id = v_id;

    IF MOD(i, 3) = 0 THEN
      helpdesk_api.close_ticket(v_id);
    END IF;

    INSERT INTO ticket_comments (ticket_id, author, body)
    VALUES (v_id, 'agent', CASE WHEN MOD(i, 10) = 0 THEN '' ELSE 'Working on it' END);
  END LOOP;
  COMMIT;
END;
/
