/* =====================================================================
   DB2 PROJECT 2026-2027 - PART 2: Q6, Q7, Q8 (AUDIT LOG, BITMAP INDEXES)
   Target: Oracle 11g XE 11.2.0.2 on Windows. Run in SQL*Plus.

   BEFORE  Run part1_admin_q1_q8.sql, part1_schema_q9_q10.sql and
           part2_plsql_q1_q5.sql first.

   HOW TO RUN
     1. Close SQL Developer. homeworku may have only 2 sessions.
     2. Open cmd and run:
          cd C:\Users\d1Ab\Downloads
          sqlplus /nolog
          @part2_audit_q6_q8.sql
     3. Type the homeworku password when asked. It is never displayed.
     The real output is saved in part2_q6_q8_output.txt, same folder.

   It can be run again. A new run DELETES the old Audit_Log and starts an
   empty one. Balances are the same before and after the script.

   READING THE OUTPUT
     Lines marked EXPECT say what should happen. They are not output.
     One error is deliberate: ORA-00439 in Q8.

   DECISIONS TO STATE IN THE REPORT
     One log    One Audit_Log serves all tables. TABLE_NAME says which one.
                Only Account has its trigger, as the question asks. Another
                table needs its own trigger of the same shape.
     JSON       Oracle 11g has no JSON functions, so the text is built by
                hand and stored in a CLOB.
     Account    "The account that executed the operation" is read as the
                database user. The Windows user is stored too.
   ===================================================================== */

SET ECHO OFF
SET VERIFY OFF
SET DEFINE ON
SET LINESIZE 160
SET PAGESIZE 100
SET LONG 2000
SET LONGCHUNKSIZE 2000
SET TRIMSPOOL ON
SET SERVEROUTPUT ON
ACCEPT hw_pwd CHAR PROMPT 'homeworku password: ' HIDE
CONNECT / AS SYSDBA
SPOOL part2_q6_q8_output.txt

/* Extra rights for Part 2. Granting them twice does no harm. */
SET ECHO ON
GRANT CREATE TRIGGER, CREATE PROCEDURE, CREATE SEQUENCE TO homeworku;
SET ECHO OFF

CONNECT homeworku/"&hw_pwd"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SHOW USER

/* Stops here if the wrong user is connected. Then removes an earlier run. */
BEGIN
  IF USER <> 'HOMEWORKU' THEN
    RAISE_APPLICATION_ERROR(-20050, 'Connect as homeworku, not as ' || USER);
  END IF;
  FOR t IN (SELECT table_name FROM user_tables
            WHERE table_name = 'AUDIT_LOG') LOOP
    FOR g IN (SELECT trigger_name FROM user_triggers
              WHERE trigger_name = 'TRG_ACCOUNT_AUDIT') LOOP
      EXECUTE IMMEDIATE 'DROP TRIGGER trg_account_audit';
    END LOOP;
    EXECUTE IMMEDIATE 'DROP TABLE Audit_Log PURGE';
  END LOOP;
  FOR s IN (SELECT sequence_name FROM user_sequences
            WHERE sequence_name = 'SEQ_AUDIT_LOG') LOOP
    EXECUTE IMMEDIATE 'DROP SEQUENCE seq_audit_log';
  END LOOP;
END;
/


/* =====================================================================
   Q6. AUDIT LOG WITH OLD AND NEW VALUES AS JSON             [homeworku]

   INSERT has only new values, DELETE has only old values, UPDATE has both.
   The three json_ functions turn a value into valid JSON:
     json_text    adds quotes and escapes \ " and control characters
     json_number  always writes a dot, even if Windows uses a comma
     json_date    writes YYYY-MM-DDTHH:MM:SS
   All three write null for an empty value.

   TEST        Insert, update and delete test account 198, then make a
               change and undo it with ROLLBACK.
   EXPECT      "No errors." for each function and the trigger.
               3 rows: INSERT with OLD empty, UPDATE with both, DELETE with
               NEW empty. The balance goes from 1000.5 to 900.25.
               The rolled back change is not in the log.
   SCREENSHOT  The table, the trigger, and the log rows.

   INTERVIEW
   A row trigger on Account writes one row to Audit_Log for each change.
   It stores :OLD and :NEW as JSON, the operation, the time and the user.
   The log is part of the same transaction, so ROLLBACK removes it too.
   ===================================================================== */
PROMPT
PROMPT ===== Q6: AUDIT LOG =====
SET ECHO ON

CREATE TABLE Audit_Log (
  Audit_ID        NUMBER(12)     CONSTRAINT pk_audit_log PRIMARY KEY,
  Table_Name      VARCHAR2(30)   NOT NULL,
  Record_ID       VARCHAR2(50)   NOT NULL,
  Operation_Type  VARCHAR2(6)    NOT NULL
    CONSTRAINT ck_audit_operation
    CHECK (Operation_Type IN ('INSERT', 'UPDATE', 'DELETE')),
  Old_Values      CLOB,
  New_Values      CLOB,
  Changed_At      TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  DB_User         VARCHAR2(30)   NOT NULL,
  OS_User         VARCHAR2(255)
);

CREATE SEQUENCE seq_audit_log;

CREATE OR REPLACE FUNCTION json_text (p_value IN VARCHAR2) RETURN VARCHAR2 IS
  v VARCHAR2(4000);
BEGIN
  IF p_value IS NULL THEN
    RETURN 'null';
  END IF;
  v := REPLACE(p_value, '\', '\\');     -- the backslash must come first
  v := REPLACE(v, '"', '\"');
  v := REPLACE(v, CHR(10), '\n');
  v := REPLACE(v, CHR(13), '\r');
  v := REPLACE(v, CHR(9),  '\t');
  v := REGEXP_REPLACE(v, '[[:cntrl:]]', ' ');
  RETURN '"' || v || '"';
END;
/
SHOW ERRORS

CREATE OR REPLACE FUNCTION json_number (p_value IN NUMBER) RETURN VARCHAR2 IS
  v VARCHAR2(60);
BEGIN
  IF p_value IS NULL THEN
    RETURN 'null';
  END IF;
  v := TO_CHAR(p_value, 'TM9', 'NLS_NUMERIC_CHARACTERS = ''.,''');
  -- Oracle writes .5 but JSON needs 0.5
  RETURN REGEXP_REPLACE(v, '^(-?)\.', '\10.');
END;
/
SHOW ERRORS

CREATE OR REPLACE FUNCTION json_date (p_value IN DATE) RETURN VARCHAR2 IS
BEGIN
  IF p_value IS NULL THEN
    RETURN 'null';
  END IF;
  RETURN '"' || TO_CHAR(p_value, 'YYYY-MM-DD"T"HH24:MI:SS') || '"';
END;
/
SHOW ERRORS

CREATE OR REPLACE TRIGGER trg_account_audit
AFTER INSERT OR UPDATE OR DELETE ON Account
FOR EACH ROW
DECLARE
  v_operation  Audit_Log.Operation_Type%TYPE;
  v_old        VARCHAR2(4000);
  v_new        VARCHAR2(4000);
BEGIN
  IF INSERTING THEN
    v_operation := 'INSERT';
  ELSIF UPDATING THEN
    v_operation := 'UPDATE';
  ELSE
    v_operation := 'DELETE';
  END IF;

  IF UPDATING OR DELETING THEN
    v_old := '{"Account_ID":'      || json_number(:OLD.Account_ID)
          || ',"Account_Number":'  || json_text(:OLD.Account_Number)
          || ',"Account_Type":'    || json_text(:OLD.Account_Type)
          || ',"Balance":'         || json_number(:OLD.Balance)
          || ',"Opening_Date":'    || json_date(:OLD.Opening_Date)
          || ',"Branch_ID":'       || json_number(:OLD.Branch_ID) || '}';
  END IF;

  IF INSERTING OR UPDATING THEN
    v_new := '{"Account_ID":'      || json_number(:NEW.Account_ID)
          || ',"Account_Number":'  || json_text(:NEW.Account_Number)
          || ',"Account_Type":'    || json_text(:NEW.Account_Type)
          || ',"Balance":'         || json_number(:NEW.Balance)
          || ',"Opening_Date":'    || json_date(:NEW.Opening_Date)
          || ',"Branch_ID":'       || json_number(:NEW.Branch_ID) || '}';
  END IF;

  INSERT INTO Audit_Log (Audit_ID, Table_Name, Record_ID, Operation_Type,
                         Old_Values, New_Values, Changed_At, DB_User, OS_User)
  VALUES (seq_audit_log.NEXTVAL, 'ACCOUNT',
          TO_CHAR(NVL(:NEW.Account_ID, :OLD.Account_ID)), v_operation,
          v_old, v_new, SYSTIMESTAMP,
          SYS_CONTEXT('USERENV', 'SESSION_USER'),
          SYS_CONTEXT('USERENV', 'OS_USER'));
END;
/
SHOW ERRORS

/* Test: one operation of each type on a temporary account */
INSERT INTO Account VALUES (198, 'ACC-"198"', 'CHECKING', 1000.50, DATE '2026-12-01', 1);
UPDATE Account SET Balance = 900.25 WHERE Account_ID = 198;
DELETE FROM Account WHERE Account_ID = 198;
COMMIT;

/* A change that is rolled back must not stay in the log */
UPDATE Account SET Balance = Balance + 1 WHERE Account_ID = 101;
ROLLBACK;

COLUMN table_name     FORMAT A10
COLUMN record_id      FORMAT A9
COLUMN operation_type FORMAT A9 HEADING OPERATION
COLUMN changed_at     FORMAT A19
COLUMN db_user        FORMAT A10
COLUMN os_user        FORMAT A25
SELECT Audit_ID, Table_Name, Record_ID, Operation_Type,
       TO_CHAR(Changed_At, 'YYYY-MM-DD HH24:MI:SS') AS changed_at,
       DB_User, OS_User
FROM   Audit_Log
ORDER  BY Audit_ID;

COLUMN old_values FORMAT A70 WORD_WRAPPED
COLUMN new_values FORMAT A70 WORD_WRAPPED
SELECT Operation_Type, Old_Values, New_Values
FROM   Audit_Log
ORDER  BY Audit_ID;

SET ECHO OFF


/* =====================================================================
   Q7. CHANGES THAT RAISED A BALANCE BY MORE THAN 10,000     [homeworku]

   The balance is read back out of the JSON with REGEXP_SUBSTR.

   TEST        Five balance changes, then the same amounts taken back so
               the data ends as it started. The log keeps all of them.
   EXPECT      Exactly 2 rows:
                 account 110, increase 15000
                 account 109, increase 12500.75
               Not listed: +10000 exactly on 106 (not MORE than 10,000),
               +500 on 101, and every decrease.
   SCREENSHOT  The query with its rows.

   INTERVIEW
   I extract Balance from the old and the new JSON and subtract.
   Only updates of Account count, because an insert has no old balance.
   ===================================================================== */
PROMPT
PROMPT ===== Q7: BALANCE INCREASES ABOVE 10,000 =====
SET ECHO ON

UPDATE Account SET Balance = Balance + 15000    WHERE Account_ID = 110;
UPDATE Account SET Balance = Balance + 12500.75 WHERE Account_ID = 109;
UPDATE Account SET Balance = Balance + 10000    WHERE Account_ID = 106;
UPDATE Account SET Balance = Balance + 500      WHERE Account_ID = 101;
COMMIT;

/* Take the test amounts back */
UPDATE Account SET Balance = Balance - 15000    WHERE Account_ID = 110;
UPDATE Account SET Balance = Balance - 12500.75 WHERE Account_ID = 109;
UPDATE Account SET Balance = Balance - 10000    WHERE Account_ID = 106;
UPDATE Account SET Balance = Balance - 500      WHERE Account_ID = 101;
COMMIT;

COLUMN account_id FORMAT A10
SELECT Audit_ID, Account_ID, old_balance, new_balance,
       new_balance - old_balance AS increase, changed_at, DB_User
FROM  (SELECT Audit_ID,
              Record_ID AS account_id,
              TO_NUMBER(TO_CHAR(REGEXP_SUBSTR(Old_Values,
                '"Balance":(-?[0-9.]+)', 1, 1, NULL, 1)),
                '999999999999D99', 'NLS_NUMERIC_CHARACTERS = ''.,''') AS old_balance,
              TO_NUMBER(TO_CHAR(REGEXP_SUBSTR(New_Values,
                '"Balance":(-?[0-9.]+)', 1, 1, NULL, 1)),
                '999999999999D99', 'NLS_NUMERIC_CHARACTERS = ''.,''') AS new_balance,
              TO_CHAR(Changed_At, 'YYYY-MM-DD HH24:MI:SS') AS changed_at,
              DB_User
       FROM   Audit_Log
       WHERE  Table_Name = 'ACCOUNT'
       AND    Operation_Type = 'UPDATE')
WHERE  new_balance - old_balance > 10000
ORDER  BY Audit_ID;

SET ECHO OFF


/* =====================================================================
   Q8. COLUMNS SUITED TO BITMAP INDEXES                      [homeworku]

   A bitmap index keeps one bitmap per distinct value, with one bit per
   row. It suits a column that:
     - has few distinct values compared with the number of rows
     - is used in WHERE or GROUP BY, often combined with other such columns
     - belongs to a table that is mostly read, not changed all the time

   Table         Column            Values                          Why
   ------------  ----------------  ------------------------------  --------------------
   Transaction   Transaction_Type  WITHDRAWAL, TRANSFER, DEPOSIT   3 values, big table
   Loan_Payment  Payment_Status    PAID, LATE                      2 values, reports
   Loan          Approval_Status   PENDING, APPROVED, REJECTED     3 values, reports
   Card          Card_Status       ACTIVE, BLOCKED, EXPIRED        3 values, combined
   Card          Card_Type         DEBIT, CREDIT                   with Card_Status
   Account       Account_Type      CHECKING, SAVINGS, BUSINESS     3 values, statistics
   Account       Branch_ID         one per branch                  few branches

   NOT suited    Primary keys, Card_Number, Account_Number, IBAN_Number,
                 Email (nearly unique), and Balance, Amount and dates
                 (many different values). They need B-tree indexes.

   THE WARNING TO MENTION
   One bitmap entry covers many rows. Changing one row locks the whole
   entry, so other sessions wait. Transaction, Loan_Payment and Account
   change all day, so in the live bank these bitmaps belong in a reporting
   copy or data warehouse. Loan and Card change less often.

   TEST        Count the distinct values, then try to create one.
   EXPECT      Few distinct values in each candidate column.
               The CREATE fails with ORA-00439: feature not enabled:
               Bit-mapped indexes. XE does not include them, Enterprise
               Edition does. The statement itself is correct.
   SCREENSHOT  The query and the ORA-00439.

   INTERVIEW
   Bitmap indexes suit columns with few values in tables that are mostly
   read. Oracle can combine several bitmaps with AND and OR very quickly.
   They are bad for busy tables, because one change locks many rows.
   ===================================================================== */
PROMPT
PROMPT ===== Q8: BITMAP INDEX CANDIDATES =====
SET ECHO ON

COLUMN table_name  FORMAT A14
COLUMN column_name FORMAT A18
          SELECT 'Transaction' AS table_name, 'Transaction_Type' AS column_name,
                 COUNT(DISTINCT Transaction_Type) AS distinct_values, COUNT(*) AS row_count FROM Transaction
UNION ALL SELECT 'Loan_Payment', 'Payment_Status',  COUNT(DISTINCT Payment_Status),  COUNT(*) FROM Loan_Payment
UNION ALL SELECT 'Loan',         'Approval_Status', COUNT(DISTINCT Approval_Status), COUNT(*) FROM Loan
UNION ALL SELECT 'Card',         'Card_Status',     COUNT(DISTINCT Card_Status),     COUNT(*) FROM Card
UNION ALL SELECT 'Card',         'Card_Type',       COUNT(DISTINCT Card_Type),       COUNT(*) FROM Card
UNION ALL SELECT 'Account',      'Account_Type',    COUNT(DISTINCT Account_Type),    COUNT(*) FROM Account
UNION ALL SELECT 'Account',      'Branch_ID',       COUNT(DISTINCT Branch_ID),       COUNT(*) FROM Account;

/* EXPECT ORA-00439 on XE */
WHENEVER SQLERROR CONTINUE
CREATE BITMAP INDEX bix_transaction_type ON Transaction (Transaction_Type);

SET ECHO OFF

/* The same statement for the others, for an Enterprise Edition database:
     CREATE BITMAP INDEX bix_payment_status  ON Loan_Payment (Payment_Status);
     CREATE BITMAP INDEX bix_approval_status ON Loan (Approval_Status);
     CREATE BITMAP INDEX bix_card_status     ON Card (Card_Status);
     CREATE BITMAP INDEX bix_card_type       ON Card (Card_Type);
     CREATE BITMAP INDEX bix_account_type    ON Account (Account_Type);
     CREATE BITMAP INDEX bix_account_branch  ON Account (Branch_ID);       */

SPOOL OFF
UNDEFINE hw_pwd
PROMPT
PROMPT Finished. The real output is in part2_q6_q8_output.txt.
PROMPT Next: @part2_indexes_q9_q10.sql
