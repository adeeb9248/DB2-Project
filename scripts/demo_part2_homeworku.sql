/* =====================================================================
   DB2 PROJECT 2026-2027 - LIVE DEMO, PART 2 (Q1 TO Q10)
   Open in SQL Developer, choose the homeworku connection, press F5.
   To show one question only, select its lines and press F5.

   Nothing is created or lost, and it can be run many times:
     - the two test payments are undone with ROLLBACK
     - the transfer is sent back, so the balances end as they started
       (Transaction gains 2 rows and Audit_Log 4 rows on each run)
   There are 5 errors on purpose. EXPECT is written above each of them.
   ===================================================================== */
SET AUTOCOMMIT OFF
SET LINESIZE 200
SET PAGESIZE 100
SET LONG 2000
SET LONGCHUNKSIZE 2000
COLUMN full_name     FORMAT A20
COLUMN customer_name FORMAT A20
COLUMN record_id     FORMAT A10
COLUMN object_name   FORMAT A25
COLUMN object_type   FORMAT A12
COLUMN description   FORMAT A25

PROMPT ===== 0. EXPECT homeworku, and every object VALID =====
SELECT USER FROM dual;
SELECT table_name FROM user_tables ORDER BY table_name;
SELECT object_name, object_type, status FROM user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE', 'TRIGGER', 'VIEW')
ORDER  BY object_type, object_name;

PROMPT ===== Q1. Net balance of every customer =====
SELECT Customer_ID, First_Name || ' ' || Last_Name AS customer_name,
       net_balance(Customer_ID) AS net_balance
FROM   Customer ORDER BY Customer_ID;

PROMPT ===== Q2. Transfer 500 from 101 to 102: before, after =====
SELECT Account_ID, Balance FROM Account WHERE Account_ID IN (101, 102) ORDER BY Account_ID;
EXECUTE transfer_money(101, 102, 500);
SELECT Account_ID, Balance FROM Account WHERE Account_ID IN (101, 102) ORDER BY Account_ID;

PROMPT EXPECT ORA-20014, not enough balance
EXECUTE transfer_money(101, 102, 1000000);

PROMPT Send the 500 back
EXECUTE transfer_money(102, 101, 500);
SELECT Account_ID, Balance FROM Account WHERE Account_ID IN (101, 102) ORDER BY Account_ID;

PROMPT ===== Q3. The card trigger =====
SELECT Card_ID, Account_ID, Card_Status, TO_CHAR(Expiration_Date, 'YYYY-MM-DD') AS expires
FROM   Card WHERE Card_ID IN (201, 204, 206) ORDER BY Card_ID;

PROMPT EXPECT ORA-20022, card 204 is BLOCKED
INSERT INTO Transaction (Transaction_ID, Transaction_Type, Amount, Sender_Account_ID, Card_ID)
VALUES (seq_transaction.NEXTVAL, 'WITHDRAWAL', 50, 103, 204);

PROMPT EXPECT ORA-20023, card 206 is past its expiration date
INSERT INTO Transaction (Transaction_ID, Transaction_Type, Amount, Sender_Account_ID, Card_ID)
VALUES (seq_transaction.NEXTVAL, 'WITHDRAWAL', 50, 105, 206);

PROMPT ===== Q4. The loan payment trigger =====
PROMPT EXPECT remaining 7000, and account 106 is 1000 lower
SELECT Account_ID, Balance FROM Account WHERE Account_ID = 106;
INSERT INTO Loan_Payment (Loan_ID, Customer_ID, Account_ID, Payment_Amount, Account_Cut_Off_Date)
VALUES (305, 5, 106, 1000, TRUNC(SYSDATE) + 5);
SELECT Loan_ID, Payment_Amount, Remaining_Balance, Payment_Status
FROM   Loan_Payment WHERE Loan_ID = 305;
SELECT Account_ID, Balance FROM Account WHERE Account_ID = 106;

PROMPT EXPECT ORA-20035, more than the loan still needs
INSERT INTO Loan_Payment (Loan_ID, Customer_ID, Account_ID, Payment_Amount, Account_Cut_Off_Date)
VALUES (301, 1, 101, 9001, TRUNC(SYSDATE));
ROLLBACK;

PROMPT ===== Q5. The view, and a payment through it =====
PROMPT EXPECT remaining 8000, and account 101 is 1000 lower, not 2000
SELECT Account_ID, Balance FROM Account WHERE Account_ID = 101;
INSERT INTO v_loan_payments (Customer_ID, Loan_ID, Account_ID, Payment_Amount, Account_Cut_Off_Date)
VALUES (1, 301, 101, 1000, TRUNC(SYSDATE) + 5);
SELECT Customer_ID, full_name, Loan_ID, Payment_Amount, Remaining_Balance, Payment_Status
FROM   v_loan_payments WHERE Customer_ID = 1 ORDER BY Payment_ID;
SELECT Account_ID, Balance FROM Account WHERE Account_ID = 101;
ROLLBACK;

PROMPT ===== Q6. The audit log: the transfers of Q2 are at the top =====
PROMPT The payments of Q4 and Q5 are not here, because ROLLBACK removed them
COLUMN old_balance FORMAT A20
COLUMN new_balance FORMAT A20
SELECT * FROM (
  SELECT Audit_ID, Record_ID, Operation_Type,
         TO_CHAR(REGEXP_SUBSTR(Old_Values, '"Balance":[-0-9.]+')) AS old_balance,
         TO_CHAR(REGEXP_SUBSTR(New_Values, '"Balance":[-0-9.]+')) AS new_balance,
         TO_CHAR(Changed_At, 'YYYY-MM-DD HH24:MI:SS') AS changed_at, DB_User
  FROM   Audit_Log ORDER BY Audit_ID DESC)
WHERE ROWNUM <= 8;

PROMPT One full row, with the JSON
COLUMN old_values FORMAT A70 WORD_WRAPPED
COLUMN new_values FORMAT A70 WORD_WRAPPED
SELECT Old_Values, New_Values FROM Audit_Log
WHERE  Audit_ID = (SELECT MAX(Audit_ID) FROM Audit_Log);

PROMPT ===== Q7. Balance increases above 10,000 =====
PROMPT EXPECT account 110 by 15000 and account 109 by 12500.75
SELECT Audit_ID, Record_ID, new_bal - old_bal AS increase
FROM  (SELECT Audit_ID, Record_ID,
              TO_NUMBER(TO_CHAR(REGEXP_SUBSTR(Old_Values, '"Balance":(-?[0-9.]+)', 1, 1, NULL, 1)),
                '999999999999D99', 'NLS_NUMERIC_CHARACTERS = ''.,''') AS old_bal,
              TO_NUMBER(TO_CHAR(REGEXP_SUBSTR(New_Values, '"Balance":(-?[0-9.]+)', 1, 1, NULL, 1)),
                '999999999999D99', 'NLS_NUMERIC_CHARACTERS = ''.,''') AS new_bal
       FROM   Audit_Log
       WHERE  Table_Name = 'ACCOUNT' AND Operation_Type = 'UPDATE')
WHERE  new_bal - old_bal > 10000
ORDER  BY Audit_ID;

PROMPT ===== Q8. Bitmap index =====
PROMPT EXPECT ORA-00439: the statement is correct, but XE has no bitmap indexes
CREATE BITMAP INDEX bix_transaction_type ON Transaction (Transaction_Type);

PROMPT ===== Q9 and Q10. The indexes =====
COLUMN index_name  FORMAT A22
COLUMN table_name  FORMAT A15
COLUMN column_name FORMAT A15
SELECT index_name, table_name, column_position, column_name
FROM   user_ind_columns WHERE index_name LIKE 'IX\_%' ESCAPE '\'
ORDER  BY index_name, column_position;

/* The table has only 14 rows, so Oracle would normally read it all, which is
   cheaper. The INDEX hint asks it to use the index, to show that plan.
   The real comparison, without a hint and with 50,000 extra rows, is in
   part2_q9_q10_output.txt. */
PROMPT ===== Q9. Plan: EXPECT INDEX RANGE SCAN on IX_PAYMENT_CUSTOMER =====
EXPLAIN PLAN SET STATEMENT_ID = 'DEMO_Q9' FOR
SELECT /*+ INDEX(Loan_Payment ix_payment_customer) */
       Payment_ID, Loan_ID, Payment_Date, Payment_Amount, Remaining_Balance
FROM   Loan_Payment WHERE Customer_ID = 3 ORDER BY Payment_Date;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'DEMO_Q9', 'BASIC +COST'));

PROMPT ===== Q10. Late loans report, then its plan =====
SELECT c.Customer_ID, c.First_Name || ' ' || c.Last_Name AS full_name,
       l.Loan_ID, l.Loan_Amount, COUNT(*) AS late_payments, SUM(p.Late_Fee) AS total_fees
FROM   Loan_Payment p
JOIN   Loan l     ON l.Loan_ID     = p.Loan_ID
JOIN   Customer c ON c.Customer_ID = l.Customer_ID
WHERE  p.Late_Fee > 0
GROUP  BY c.Customer_ID, c.First_Name, c.Last_Name, l.Loan_ID, l.Loan_Amount
ORDER  BY total_fees DESC, l.Loan_ID;

EXPLAIN PLAN SET STATEMENT_ID = 'DEMO_Q10' FOR
SELECT c.Customer_ID, c.First_Name || ' ' || c.Last_Name AS full_name,
       l.Loan_ID, l.Loan_Amount, COUNT(*) AS late_payments, SUM(p.Late_Fee) AS total_fees
FROM   Loan_Payment p
JOIN   Loan l     ON l.Loan_ID     = p.Loan_ID
JOIN   Customer c ON c.Customer_ID = l.Customer_ID
WHERE  p.Late_Fee > 0
GROUP  BY c.Customer_ID, c.First_Name, c.Last_Name, l.Loan_ID, l.Loan_Amount
ORDER  BY total_fees DESC, l.Loan_ID;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'DEMO_Q10', 'BASIC +COST'));

PROMPT ===== FINISHED. Q11 (deadlock) is in part2_deadlock_q11.sql, step by step =====
