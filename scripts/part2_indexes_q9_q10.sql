/* =====================================================================
   DB2 PROJECT 2026-2027 - PART 2: Q9 AND Q10 (INDEXES, EXPLAIN PLAN)
   Target: Oracle 11g XE 11.2.0.2 on Windows. Run in SQL*Plus.

   BEFORE  Run part2_audit_q6_q8.sql first, and the scripts before it.

   HOW TO RUN
     1. Close SQL Developer and every other homeworku session. AUTOTRACE
        opens a second session, and homeworku may have only 2.
     2. Open cmd and run:
          cd C:\Users\d1Ab\Downloads
          sqlplus /nolog
          @part2_indexes_q9_q10.sql
     3. Type the homeworku password when asked. It is never displayed.
     The real output is saved in part2_q9_q10_output.txt, same folder.
     It takes about a minute. No restart.

   It can be run again, for example to show the plans in the interview.
   If it stops halfway, run it again: it first removes what was left.

   WHY IT LOADS EXTRA ROWS
     With 14 payments the whole table fits in a few blocks, and reading it
     all is already the cheapest plan. So the script adds 2,000 customers,
     2,000 loans and 50,000 payments, all with IDs from 500001 up, and
     deletes them at the end. The new indexes stay.
     The payment triggers are off only while these rows are added and
     removed, so no account balance changes.

   TWO KINDS OF NUMBERS
     Cost            the optimizer's estimate, from EXPLAIN PLAN
     physical reads  blocks really read from disk, from AUTOTRACE.
                     The buffer cache is emptied before each measurement,
                     so before and after are compared fairly.
     Your numbers will differ a little from any other machine.
   ===================================================================== */

SET ECHO OFF
SET VERIFY OFF
SET DEFINE ON
SET LINESIZE 160
SET PAGESIZE 100
SET TRIMSPOOL ON
SET FEEDBACK ON
ACCEPT hw_pwd CHAR PROMPT 'homeworku password: ' HIDE
CONNECT / AS SYSDBA
SPOOL part2_q9_q10_output.txt

/* AUTOTRACE needs to read these three views */
GRANT SELECT ON v_$sesstat  TO homeworku;
GRANT SELECT ON v_$statname TO homeworku;
GRANT SELECT ON v_$mystat   TO homeworku;

CONNECT homeworku/"&hw_pwd"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SHOW USER

/* ------------------------------------------------- 0. PREPARE [homeworku]
   Removes an earlier run, then loads the extra rows. */
BEGIN
  IF USER <> 'HOMEWORKU' THEN
    RAISE_APPLICATION_ERROR(-20050, 'Connect as homeworku, not as ' || USER);
  END IF;
  FOR i IN (SELECT index_name FROM user_indexes
            WHERE index_name IN ('IX_PAYMENT_CUSTOMER', 'IX_PAYMENT_LATE',
                                 'IX_LOAN_REPORT', 'IX_CUSTOMER_NAME')) LOOP
    EXECUTE IMMEDIATE 'DROP INDEX ' || i.index_name;
  END LOOP;
END;
/

PROMPT
PROMPT ===== Q10: THE REPORT ON THE PROJECT DATA (NO EXTRA ROWS YET) =====
PROMPT EXPECT 4 loans: 303 (125), 302 (100), 301 (25), 304 (15)
COLUMN full_name FORMAT A20
COLUMN last_late FORMAT A10
SET ECHO ON
SELECT c.Customer_ID,
       c.First_Name || ' ' || c.Last_Name         AS full_name,
       l.Loan_ID,
       l.Loan_Amount,
       COUNT(*)                                   AS late_payments,
       SUM(p.Late_Fee)                            AS total_fees,
       TO_CHAR(MAX(p.Payment_Date), 'YYYY-MM-DD') AS last_late
FROM   Loan_Payment p
JOIN   Loan l     ON l.Loan_ID     = p.Loan_ID
JOIN   Customer c ON c.Customer_ID = l.Customer_ID
WHERE  p.Late_Fee > 0
AND    p.Payment_ID < 500001
GROUP  BY c.Customer_ID, c.First_Name, c.Last_Name, l.Loan_ID, l.Loan_Amount
ORDER  BY total_fees DESC, l.Loan_ID;
SET ECHO OFF

PROMPT
PROMPT ===== LOADING THE EXTRA ROWS =====
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE Loan_Payment DISABLE ALL TRIGGERS';

  DELETE FROM Loan_Payment WHERE Payment_ID  >= 500001;
  DELETE FROM Loan         WHERE Loan_ID     >= 500001;
  DELETE FROM Customer     WHERE Customer_ID >= 500001;

  INSERT INTO Customer
  SELECT 500000 + LEVEL, 'Test' || LEVEL, 'Customer' || LEVEL, DATE '1980-01-01' + LEVEL,
         'Extra row for the index test', '0900000000', 'test' || LEVEL || '@example.com'
  FROM   dual CONNECT BY LEVEL <= 2000;

  INSERT INTO Loan
  SELECT 500000 + LEVEL, 6000, 5, 60, DATE '2024-01-01', 'APPROVED', 500000 + LEVEL
  FROM   dual CONNECT BY LEVEL <= 2000;

  /* 25 monthly payments of 100 per loan, stored in date order as in a real
     bank. About 1 in 20 is 10 days late, with a fee of 10 to 50. */
  INSERT INTO Loan_Payment
  SELECT 500000 + (m - 1) * 2000 + k, 500000 + k, 500000 + k,
         101 + MOD(k, 10),
         ADD_MONTHS(DATE '2024-02-01', m - 1)
           + CASE WHEN MOD(k * 7 + m * 3, 20) = 0 THEN 10 ELSE 0 END,
         100, 6000 - 100 * m,
         CASE WHEN MOD(k * 7 + m * 3, 20) = 0 THEN 'LATE' ELSE 'PAID' END,
         CASE WHEN MOD(k * 7 + m * 3, 20) = 0 THEN 10 + MOD(k, 5) * 10 END,
         ADD_MONTHS(DATE '2024-02-01', m - 1)
  FROM  (SELECT LEVEL AS m FROM dual CONNECT BY LEVEL <= 25),
        (SELECT LEVEL AS k FROM dual CONNECT BY LEVEL <= 2000)
  ORDER  BY m, k;
  COMMIT;

  EXECUTE IMMEDIATE 'ALTER TABLE Loan_Payment ENABLE ALL TRIGGERS';

  /* The optimizer needs fresh statistics to estimate correctly */
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'CUSTOMER',     cascade => TRUE,
    method_opt => 'FOR ALL COLUMNS SIZE 1');
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'LOAN',         cascade => TRUE,
    method_opt => 'FOR ALL COLUMNS SIZE 1');
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'LOAN_PAYMENT', cascade => TRUE,
    method_opt => 'FOR ALL COLUMNS SIZE 1');
EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    EXECUTE IMMEDIATE 'ALTER TABLE Loan_Payment ENABLE ALL TRIGGERS';
    RAISE;
END;
/

SELECT table_name, num_rows, blocks FROM user_tables
WHERE  table_name IN ('CUSTOMER', 'LOAN', 'LOAN_PAYMENT')
ORDER  BY table_name;


/* =====================================================================
   Q9. LOAN PAYMENTS OF ONE CUSTOMER

   TEST        EXPLAIN PLAN and AUTOTRACE before the index, then after.
   EXPECT      Before: TABLE ACCESS FULL on LOAN_PAYMENT, plus a SORT.
               After:  INDEX RANGE SCAN on IX_PAYMENT_CUSTOMER, then
                       TABLE ACCESS BY INDEX ROWID. No SORT, because the
                       index already holds the payments in date order.
               Cost and physical reads fall sharply.
   SCREENSHOT  Both plans and both sets of statistics.

   INTERVIEW
   Oracle does not index foreign keys by itself, so the daily query read
   the whole table. An index on (Customer_ID, Payment_Date) goes straight
   to that customer's rows, already sorted by date.
   ===================================================================== */
PROMPT
PROMPT ===== Q9: PLAN BEFORE THE INDEX =====
SET ECHO ON
EXPLAIN PLAN SET STATEMENT_ID = 'Q9_BEFORE' FOR
SELECT p.Payment_ID, p.Loan_ID,
       TO_CHAR(p.Payment_Date, 'YYYY-MM-DD') AS paid_on, p.Payment_Amount,
       p.Remaining_Balance, p.Payment_Status, p.Late_Fee
FROM   Loan_Payment p
WHERE  p.Customer_ID = 3
ORDER  BY p.Payment_Date;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'Q9_BEFORE', 'TYPICAL'));
SET ECHO OFF

/* First run. It also loads the query into memory, so the measured run
   below counts only the query's own reads. */
SET ECHO ON
SELECT p.Payment_ID, p.Loan_ID,
       TO_CHAR(p.Payment_Date, 'YYYY-MM-DD') AS paid_on, p.Payment_Amount,
       p.Remaining_Balance, p.Payment_Status, p.Late_Fee
FROM   Loan_Payment p
WHERE  p.Customer_ID = 3
ORDER  BY p.Payment_Date;
SET ECHO OFF

CONNECT / AS SYSDBA
ALTER SYSTEM FLUSH BUFFER_CACHE;
CONNECT homeworku/"&hw_pwd"

PROMPT
PROMPT ===== Q9: REAL READS BEFORE THE INDEX =====
SET AUTOTRACE TRACEONLY STATISTICS
SELECT p.Payment_ID, p.Loan_ID,
       TO_CHAR(p.Payment_Date, 'YYYY-MM-DD') AS paid_on, p.Payment_Amount,
       p.Remaining_Balance, p.Payment_Status, p.Late_Fee
FROM   Loan_Payment p
WHERE  p.Customer_ID = 3
ORDER  BY p.Payment_Date;
SET AUTOTRACE OFF

PROMPT
PROMPT ===== Q9: THE INDEX, AND THE PLAN AFTER IT =====
SET ECHO ON
CREATE INDEX ix_payment_customer ON Loan_Payment (Customer_ID, Payment_Date);

EXPLAIN PLAN SET STATEMENT_ID = 'Q9_AFTER' FOR
SELECT p.Payment_ID, p.Loan_ID,
       TO_CHAR(p.Payment_Date, 'YYYY-MM-DD') AS paid_on, p.Payment_Amount,
       p.Remaining_Balance, p.Payment_Status, p.Late_Fee
FROM   Loan_Payment p
WHERE  p.Customer_ID = 3
ORDER  BY p.Payment_Date;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'Q9_AFTER', 'TYPICAL'));

SELECT p.Payment_ID, p.Loan_ID,
       TO_CHAR(p.Payment_Date, 'YYYY-MM-DD') AS paid_on, p.Payment_Amount,
       p.Remaining_Balance, p.Payment_Status, p.Late_Fee
FROM   Loan_Payment p
WHERE  p.Customer_ID = 3
ORDER  BY p.Payment_Date;
SET ECHO OFF

CONNECT / AS SYSDBA
ALTER SYSTEM FLUSH BUFFER_CACHE;
CONNECT homeworku/"&hw_pwd"

PROMPT
PROMPT ===== Q9: REAL READS AFTER THE INDEX =====
SET AUTOTRACE TRACEONLY STATISTICS
SELECT p.Payment_ID, p.Loan_ID,
       TO_CHAR(p.Payment_Date, 'YYYY-MM-DD') AS paid_on, p.Payment_Amount,
       p.Remaining_Balance, p.Payment_Status, p.Late_Fee
FROM   Loan_Payment p
WHERE  p.Customer_ID = 3
ORDER  BY p.Payment_Date;
SET AUTOTRACE OFF


/* =====================================================================
   Q10. LATE LOANS REPORT

   WHY THE COST IS HIGH BEFORE
     1. Late_Fee has no index, so Oracle reads every block of Loan_Payment
        to find the few late payments: TABLE ACCESS FULL.
     2. Loan and Customer are also read in full for the joins, although the
        report needs only 2 or 3 of their columns.
     3. A full scan reads up to the high water mark, whole rows included,
        so most of what comes from disk is thrown away.
     The HASH JOINs, the GROUP BY and the final sort add a little CPU cost.
     The index from Q9 does not help: it does not contain Late_Fee.

   THE COVERING INDEXES
     Each one holds every column the report needs from its table, so Oracle
     never visits the table.
       ix_payment_late   (Late_Fee, Loan_ID, Payment_Date)
                         Late_Fee comes first because the filter is on it.
       ix_loan_report    (Loan_ID, Customer_ID, Loan_Amount)
       ix_customer_name  (Customer_ID, First_Name, Last_Name)

   EXPECT      Before: TABLE ACCESS FULL on all three tables.
               After:  only INDEX operations. Loan_Payment is read by an
                       INDEX RANGE SCAN on Late_Fee > 0. No TABLE ACCESS.
               Lower cost and far fewer physical reads.
   SCREENSHOT  The report on the project data (top of the output), both
               plans, the CREATE INDEX statements, both statistics.

   INTERVIEW
   A covering index contains all the columns a query needs, so Oracle reads
   the index only. The filter column goes first, so it reads only late
   payments. The price is more disk space and slower inserts and updates.
   ===================================================================== */
PROMPT
PROMPT ===== Q10: PLAN BEFORE THE INDEXES =====
SET ECHO ON
EXPLAIN PLAN SET STATEMENT_ID = 'Q10_BEFORE' FOR
SELECT c.Customer_ID,
       c.First_Name || ' ' || c.Last_Name AS full_name,
       l.Loan_ID,
       l.Loan_Amount,
       COUNT(*)            AS late_payments,
       SUM(p.Late_Fee)     AS total_fees,
       MAX(p.Payment_Date) AS last_late
FROM   Loan_Payment p
JOIN   Loan l     ON l.Loan_ID     = p.Loan_ID
JOIN   Customer c ON c.Customer_ID = l.Customer_ID
WHERE  p.Late_Fee > 0
GROUP  BY c.Customer_ID, c.First_Name, c.Last_Name, l.Loan_ID, l.Loan_Amount
ORDER  BY total_fees DESC, l.Loan_ID;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'Q10_BEFORE', 'TYPICAL'));
SET ECHO OFF

/* Runs the report once without printing its rows, then measures it */
SET AUTOTRACE TRACEONLY STATISTICS
SET TERMOUT OFF
SPOOL OFF
SELECT c.Customer_ID,
       c.First_Name || ' ' || c.Last_Name AS full_name,
       l.Loan_ID,
       l.Loan_Amount,
       COUNT(*)            AS late_payments,
       SUM(p.Late_Fee)     AS total_fees,
       MAX(p.Payment_Date) AS last_late
FROM   Loan_Payment p
JOIN   Loan l     ON l.Loan_ID     = p.Loan_ID
JOIN   Customer c ON c.Customer_ID = l.Customer_ID
WHERE  p.Late_Fee > 0
GROUP  BY c.Customer_ID, c.First_Name, c.Last_Name, l.Loan_ID, l.Loan_Amount
ORDER  BY total_fees DESC, l.Loan_ID;
SET AUTOTRACE OFF
SPOOL part2_q9_q10_output.txt APPEND
SET TERMOUT ON

CONNECT / AS SYSDBA
ALTER SYSTEM FLUSH BUFFER_CACHE;
CONNECT homeworku/"&hw_pwd"

PROMPT
PROMPT ===== Q10: REAL READS BEFORE THE INDEXES =====
SET AUTOTRACE TRACEONLY STATISTICS
SELECT c.Customer_ID,
       c.First_Name || ' ' || c.Last_Name AS full_name,
       l.Loan_ID,
       l.Loan_Amount,
       COUNT(*)            AS late_payments,
       SUM(p.Late_Fee)     AS total_fees,
       MAX(p.Payment_Date) AS last_late
FROM   Loan_Payment p
JOIN   Loan l     ON l.Loan_ID     = p.Loan_ID
JOIN   Customer c ON c.Customer_ID = l.Customer_ID
WHERE  p.Late_Fee > 0
GROUP  BY c.Customer_ID, c.First_Name, c.Last_Name, l.Loan_ID, l.Loan_Amount
ORDER  BY total_fees DESC, l.Loan_ID;
SET AUTOTRACE OFF

PROMPT
PROMPT ===== Q10: THE COVERING INDEXES, AND THE PLAN AFTER THEM =====
SET ECHO ON
CREATE INDEX ix_payment_late  ON Loan_Payment (Late_Fee, Loan_ID, Payment_Date);
CREATE INDEX ix_loan_report   ON Loan (Loan_ID, Customer_ID, Loan_Amount);
CREATE INDEX ix_customer_name ON Customer (Customer_ID, First_Name, Last_Name);

EXPLAIN PLAN SET STATEMENT_ID = 'Q10_AFTER' FOR
SELECT c.Customer_ID,
       c.First_Name || ' ' || c.Last_Name AS full_name,
       l.Loan_ID,
       l.Loan_Amount,
       COUNT(*)            AS late_payments,
       SUM(p.Late_Fee)     AS total_fees,
       MAX(p.Payment_Date) AS last_late
FROM   Loan_Payment p
JOIN   Loan l     ON l.Loan_ID     = p.Loan_ID
JOIN   Customer c ON c.Customer_ID = l.Customer_ID
WHERE  p.Late_Fee > 0
GROUP  BY c.Customer_ID, c.First_Name, c.Last_Name, l.Loan_ID, l.Loan_Amount
ORDER  BY total_fees DESC, l.Loan_ID;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'Q10_AFTER', 'TYPICAL'));
SET ECHO OFF

SET AUTOTRACE TRACEONLY STATISTICS
SET TERMOUT OFF
SPOOL OFF
SELECT c.Customer_ID,
       c.First_Name || ' ' || c.Last_Name AS full_name,
       l.Loan_ID,
       l.Loan_Amount,
       COUNT(*)            AS late_payments,
       SUM(p.Late_Fee)     AS total_fees,
       MAX(p.Payment_Date) AS last_late
FROM   Loan_Payment p
JOIN   Loan l     ON l.Loan_ID     = p.Loan_ID
JOIN   Customer c ON c.Customer_ID = l.Customer_ID
WHERE  p.Late_Fee > 0
GROUP  BY c.Customer_ID, c.First_Name, c.Last_Name, l.Loan_ID, l.Loan_Amount
ORDER  BY total_fees DESC, l.Loan_ID;
SET AUTOTRACE OFF
SPOOL part2_q9_q10_output.txt APPEND
SET TERMOUT ON

CONNECT / AS SYSDBA
ALTER SYSTEM FLUSH BUFFER_CACHE;
CONNECT homeworku/"&hw_pwd"

PROMPT
PROMPT ===== Q10: REAL READS AFTER THE INDEXES =====
SET AUTOTRACE TRACEONLY STATISTICS
SELECT c.Customer_ID,
       c.First_Name || ' ' || c.Last_Name AS full_name,
       l.Loan_ID,
       l.Loan_Amount,
       COUNT(*)            AS late_payments,
       SUM(p.Late_Fee)     AS total_fees,
       MAX(p.Payment_Date) AS last_late
FROM   Loan_Payment p
JOIN   Loan l     ON l.Loan_ID     = p.Loan_ID
JOIN   Customer c ON c.Customer_ID = l.Customer_ID
WHERE  p.Late_Fee > 0
GROUP  BY c.Customer_ID, c.First_Name, c.Last_Name, l.Loan_ID, l.Loan_Amount
ORDER  BY total_fees DESC, l.Loan_ID;
SET AUTOTRACE OFF


/* ------------------------------------------- CLEAN UP [homeworku]
   Removes the extra rows and gives their space back. The indexes stay. */
PROMPT
PROMPT ===== REMOVING THE EXTRA ROWS =====
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE Loan_Payment DISABLE ALL TRIGGERS';
  DELETE FROM Loan_Payment WHERE Payment_ID  >= 500001;
  DELETE FROM Loan         WHERE Loan_ID     >= 500001;
  DELETE FROM Customer     WHERE Customer_ID >= 500001;
  COMMIT;
  EXECUTE IMMEDIATE 'ALTER TABLE Loan_Payment ENABLE ALL TRIGGERS';

  FOR t IN (SELECT table_name FROM user_tables
            WHERE table_name IN ('CUSTOMER', 'LOAN', 'LOAN_PAYMENT')) LOOP
    EXECUTE IMMEDIATE 'ALTER TABLE ' || t.table_name || ' ENABLE ROW MOVEMENT';
    EXECUTE IMMEDIATE 'ALTER TABLE ' || t.table_name || ' SHRINK SPACE CASCADE';
    EXECUTE IMMEDIATE 'ALTER TABLE ' || t.table_name || ' DISABLE ROW MOVEMENT';
    DBMS_STATS.GATHER_TABLE_STATS(USER, t.table_name, cascade => TRUE);
  END LOOP;
  /* The ALTER TABLE commands mark dependent code for recompiling */
  DBMS_UTILITY.COMPILE_SCHEMA(USER, FALSE);
EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    EXECUTE IMMEDIATE 'ALTER TABLE Loan_Payment ENABLE ALL TRIGGERS';
    RAISE;
END;
/

/* EXPECT the project's own rows only (8, 8, 14 if nothing was added),
   every trigger ENABLED, every object VALID, and the four new indexes */
          SELECT 'Customer' AS table_name, COUNT(*) AS row_count FROM Customer
UNION ALL SELECT 'Loan',         COUNT(*) FROM Loan
UNION ALL SELECT 'Loan_Payment', COUNT(*) FROM Loan_Payment;

COLUMN object_name FORMAT A25
SELECT trigger_name AS object_name, status FROM user_triggers ORDER BY trigger_name;

SELECT object_name, object_type, status FROM user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE', 'TRIGGER', 'VIEW')
ORDER  BY object_type, object_name;

SELECT index_name, table_name, status FROM user_indexes
WHERE  index_name LIKE 'IX\_%' ESCAPE '\'
ORDER  BY index_name;

SPOOL OFF
UNDEFINE hw_pwd
PROMPT
PROMPT Finished. The real output is in part2_q9_q10_output.txt.
PROMPT Next: part2_deadlock_q11.sql, step by step in SQL Developer.
