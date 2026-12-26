/* =====================================================================
   DB2 PROJECT 2026-2027 - PART 2: Q1 TO Q5 (PL/SQL AND TRIGGERS)
   Target: Oracle 11g XE 11.2.0.2 on Windows. Run in SQL*Plus.

   BEFORE  Run part1_admin_q1_q8.sql and part1_schema_q9_q10.sql first.

   HOW TO RUN
     1. Close SQL Developer. homeworku may have only 2 sessions.
     2. Give homeworku the new privileges, once. In cmd:
          sqlplus / as sysdba
          GRANT CREATE VIEW, CREATE PROCEDURE, CREATE TRIGGER,
                CREATE SEQUENCE TO homeworku;
          EXIT
        Part 1, Q6 allowed only connecting and creating tables, so take
        its screenshots before this step.
     3. Then, still in cmd:
          cd C:\Users\d1Ab\Downloads
          sqlplus homeworku
     4. Type the homeworku password, then run:
          @part2_plsql_q1_q5.sql
     The real output is saved in part2_plsql_output.txt, same folder.
     The script can be run again. The only difference is ORA-00955 for the
     two sequences, because they already exist. That is harmless.

   WHAT IT CREATES
     Q1  function   net_balance
     Q2  procedure  transfer_money        sequence seq_transaction
     Q3  trigger    trg_check_card        on Transaction
     Q4  trigger    trg_loan_payment      on Loan_Payment
                                          sequence seq_payment
     Q5  view       v_loan_payments
         trigger    trg_v_loan_payments   INSTEAD OF INSERT on the view

   THE TESTS LEAVE THE BALANCES AS THEY WERE
     Card and payment tests end with ROLLBACK. transfer_money commits by
     itself, so its test sends the same amount back. Transaction keeps
     those 2 rows.

   READING THE OUTPUT
     Lines marked EXPECT say what should happen. They are not output.
     Only part2_plsql_output.txt and your screenshots are real output.
     Errors ORA-20001 to ORA-20037 are ours, raised on purpose:
     20001 is Q1, 2001x is Q2, 2002x is Q3, 2003x is Q4.

   DECISIONS TO STATE IN THE REPORT
     Q1  Only APPROVED loans count as debt. What is unpaid is the loan
         amount minus its payments, without interest or late fees.
     Q3  A card transaction must be on the card's own account. In this
         schema that is always Sender_Account_ID.
     Q4  The deduction is Payment_Amount only. Late_Fee is stored, but it
         is not taken from the account.
     Q4  The borrower must be an owner of the account that pays.
     Q4  Payment_Status is set from the dates: LATE after the due date.
     Q4  The trigger works on new payments only, as the question says.
         Editing or deleting an old payment does not refund the account.
   ===================================================================== */

SET ECHO OFF
SET DEFINE OFF
SET LINESIZE 160
SET PAGESIZE 100
SET TRIMSPOOL ON
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
ALTER SESSION SET NLS_DATE_FORMAT = 'YYYY-MM-DD';

/* Stops the script if the user or the privileges are wrong */
DECLARE
  v_count NUMBER;
BEGIN
  IF USER <> 'HOMEWORKU' THEN
    RAISE_APPLICATION_ERROR(-20001, 'Connect as homeworku, not as ' || USER);
  END IF;
  SELECT COUNT(*) INTO v_count FROM session_privs
  WHERE  privilege IN ('CREATE VIEW', 'CREATE PROCEDURE',
                       'CREATE TRIGGER', 'CREATE SEQUENCE');
  IF v_count < 4 THEN
    RAISE_APPLICATION_ERROR(-20001, 'Privileges missing: do step 2 of HOW TO RUN');
  END IF;
END;
/

SPOOL part2_plsql_output.txt
SHOW USER

COLUMN full_name     FORMAT A16
COLUMN customer_name FORMAT A16
COLUMN description   FORMAT A20
COLUMN object_name   FORMAT A22


/* =====================================================================
   Q1. FUNCTION: NET BALANCE OF A CUSTOMER

   Net balance = SUM(balance x ownership share) - unpaid loan amounts.

   TEST        1. The query the question asks for: number, name, balance.
               2. The two parts of the formula, calculated separately.
               3. A customer that does not exist.
   EXPECT      1. 8 rows. For example customer 1 has 8970:
                  account 101      14550 x 1.0 = 14550
                  account 103       5700 x 0.6 =  3420
                  loan 301 unpaid  12000 - 3000 = 9000
                  14550 + 3420 - 9000 = 8970
               2. DIFFERENCE is 0 on every row.
               3. ORA-20001
   SCREENSHOT  The function, and the output of test 1.

   INTERVIEW
   The function adds the customer's share of each account and subtracts
   what is still unpaid on approved loans. It only reads data, so it can be
   called inside a SELECT. NVL turns "no rows" into 0 instead of NULL.
   ===================================================================== */
PROMPT
PROMPT ===== Q1: FUNCTION net_balance =====
SET ECHO ON

CREATE OR REPLACE FUNCTION net_balance (p_customer_id IN NUMBER)
RETURN NUMBER
IS
  v_exists   NUMBER;
  v_accounts NUMBER;
  v_loans    NUMBER;
  v_paid     NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_exists
  FROM   Customer
  WHERE  Customer_ID = p_customer_id;

  IF v_exists = 0 THEN
    RAISE_APPLICATION_ERROR(-20001, 'Customer ' || p_customer_id || ' does not exist');
  END IF;

  -- The customer's share of every account
  SELECT NVL(SUM(a.Balance * ca.Ownership_Share), 0) INTO v_accounts
  FROM   Customer_Account ca
  JOIN   Account a ON a.Account_ID = ca.Account_ID
  WHERE  ca.Customer_ID = p_customer_id;

  -- Approved loans, and what was paid on them so far
  SELECT NVL(SUM(Loan_Amount), 0) INTO v_loans
  FROM   Loan
  WHERE  Customer_ID = p_customer_id
  AND    Approval_Status = 'APPROVED';

  SELECT NVL(SUM(p.Payment_Amount), 0) INTO v_paid
  FROM   Loan_Payment p
  JOIN   Loan l ON l.Loan_ID = p.Loan_ID
  WHERE  l.Customer_ID = p_customer_id
  AND    l.Approval_Status = 'APPROVED';

  RETURN ROUND(v_accounts - (v_loans - v_paid), 2);
END;
/
SHOW ERRORS

/* Test 1. The query the question asks for */
SELECT Customer_ID,
       First_Name || ' ' || Last_Name AS customer_name,
       net_balance(Customer_ID)       AS net_balance
FROM   Customer
ORDER  BY Customer_ID;

/* Test 2. The same result without the function. EXPECT difference = 0 */
SELECT c.Customer_ID, a.in_accounts, NVL(l.unpaid, 0) AS unpaid_loans,
       net_balance(c.Customer_ID) AS net_balance,
       net_balance(c.Customer_ID) - (a.in_accounts - NVL(l.unpaid, 0)) AS difference
FROM   Customer c
JOIN  (SELECT ca.Customer_ID, SUM(x.Balance * ca.Ownership_Share) AS in_accounts
       FROM   Customer_Account ca JOIN Account x ON x.Account_ID = ca.Account_ID
       GROUP  BY ca.Customer_ID) a ON a.Customer_ID = c.Customer_ID
LEFT   JOIN
      (SELECT n.Customer_ID,
              SUM(n.Loan_Amount - (SELECT NVL(SUM(p.Payment_Amount), 0)
                                   FROM   Loan_Payment p
                                   WHERE  p.Loan_ID = n.Loan_ID)) AS unpaid
       FROM   Loan n WHERE n.Approval_Status = 'APPROVED'
       GROUP  BY n.Customer_ID) l ON l.Customer_ID = c.Customer_ID
ORDER  BY c.Customer_ID;

WHENEVER SQLERROR CONTINUE
/* Test 3. EXPECT ORA-20001, customer 999 does not exist */
SELECT net_balance(999) FROM dual;

SET ECHO OFF


/* =====================================================================
   Q2. PROCEDURE: INTERNAL TRANSFER

   The steps are in the order of the question. The sender's row is locked
   with SELECT ... FOR UPDATE before its balance is read, so nobody can
   change it between the check and the deduction.

   TEST        1. Transfer 500 from 101 to 102, then look at the balances
                  and at the new row in Transaction.
               2. Six transfers that must be refused.
               3. Balances after the refused transfers.
               4. Send the 500 back.
   EXPECT      1. 101 goes from 14550 to 14050, 102 from 7600 to 8100, and
                  the total stays 22150. One new TRANSFER row.
               2. A. ORA-20011 amount is zero or negative
                  B. ORA-20011 amount has more than 2 decimals
                  C. ORA-20012 same account
                  D. ORA-20013 sender does not exist
                  E. ORA-20014 not enough balance
                  F. ORA-20015 receiver does not exist
               3. The same balances as after test 1.
               4. 14550 and 7600 again.
   SCREENSHOT  The procedure, test 1, and the six errors.

   INTERVIEW
   The debit, the credit and the Transaction row are one transaction: all
   are saved by one COMMIT, or all are undone by ROLLBACK. FOR UPDATE locks
   the row, so two transfers cannot spend the same money.
   Two opposite transfers at the same moment can still deadlock, because
   each one locks its own sender first. Q11 explains this and fixes it.
   ===================================================================== */
PROMPT
PROMPT ===== Q2: PROCEDURE transfer_money =====
SET ECHO ON

/* IDs in the test data end at 529. ORA-00955 on a second run is harmless. */
CREATE SEQUENCE seq_transaction START WITH 1000;

CREATE OR REPLACE PROCEDURE transfer_money (
  p_sender   IN NUMBER,
  p_receiver IN NUMBER,
  p_amount   IN NUMBER,
  p_card_id  IN NUMBER DEFAULT NULL)
IS
  v_balance  Account.Balance%TYPE;
  v_receiver Account.Account_ID%TYPE;
BEGIN
  -- 1. The amount is valid
  IF p_amount IS NULL OR p_amount <= 0 OR p_amount <> ROUND(p_amount, 2) THEN
    RAISE_APPLICATION_ERROR(-20011,
      'The amount must be above 0, with at most 2 decimals');
  END IF;

  -- 2. The two accounts are different
  IF p_sender = p_receiver THEN
    RAISE_APPLICATION_ERROR(-20012, 'Sender and receiver are the same account');
  END IF;

  -- 3. Lock the sender, check that it exists and has enough balance
  BEGIN
    SELECT Balance INTO v_balance
    FROM   Account
    WHERE  Account_ID = p_sender
    FOR UPDATE;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20013, 'Sender account does not exist');
  END;

  IF v_balance < p_amount THEN
    RAISE_APPLICATION_ERROR(-20014, 'Not enough balance in the sender account');
  END IF;

  -- 4. The receiver exists. The lock keeps it from being deleted meanwhile
  BEGIN
    SELECT Account_ID INTO v_receiver
    FROM   Account
    WHERE  Account_ID = p_receiver
    FOR UPDATE;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20015, 'Receiver account does not exist');
  END;

  -- 5. Debit, credit, and record the movement
  UPDATE Account SET Balance = Balance - p_amount WHERE Account_ID = p_sender;
  UPDATE Account SET Balance = Balance + p_amount WHERE Account_ID = p_receiver;

  INSERT INTO Transaction (Transaction_ID, Transaction_Date, Transaction_Type,
                           Amount, Description, Sender_Account_ID,
                           Receiver_Account_ID, Card_ID)
  VALUES (seq_transaction.NEXTVAL, SYSDATE, 'TRANSFER',
          p_amount, 'Internal transfer', p_sender, p_receiver, p_card_id);

  COMMIT;
EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    RAISE;
END;
/
SHOW ERRORS

/* Test 1. A valid transfer: before, transfer, after */
SELECT Account_ID, Balance FROM Account WHERE Account_ID IN (101, 102) ORDER BY Account_ID;

EXECUTE transfer_money(101, 102, 500);

SELECT Account_ID, Balance FROM Account WHERE Account_ID IN (101, 102) ORDER BY Account_ID;

SELECT Transaction_Type, Amount, Description, Sender_Account_ID, Receiver_Account_ID
FROM   Transaction
WHERE  Transaction_ID = (SELECT MAX(Transaction_ID) FROM Transaction);

/* Test 2A. EXPECT ORA-20011 */
EXECUTE transfer_money(101, 102, -50);

/* Test 2B. EXPECT ORA-20011 */
EXECUTE transfer_money(101, 102, 10.005);

/* Test 2C. EXPECT ORA-20012 */
EXECUTE transfer_money(101, 101, 50);

/* Test 2D. EXPECT ORA-20013 */
EXECUTE transfer_money(999, 102, 50);

/* Test 2E. EXPECT ORA-20014 */
EXECUTE transfer_money(101, 102, 1000000);

/* Test 2F. EXPECT ORA-20015 */
EXECUTE transfer_money(101, 999, 50);

/* Test 3. EXPECT the same balances as after test 1 */
SELECT Account_ID, Balance FROM Account WHERE Account_ID IN (101, 102) ORDER BY Account_ID;

/* Test 4. Send the money back */
EXECUTE transfer_money(102, 101, 500);

SELECT Account_ID, Balance FROM Account WHERE Account_ID IN (101, 102) ORDER BY Account_ID;

SET ECHO OFF


/* =====================================================================
   Q3. TRIGGER: CHECK THE CARD OF A TRANSACTION

   Runs before a row is written to Transaction, only when it has a card.

   TEST        1. A valid card, and a transaction without a card.
               2. Five card transactions that must be refused.
               3. A transfer with a blocked card, through transfer_money.
   EXPECT      1. "1 row created." twice.
               2. A. ORA-20021 card 999 does not exist
                  B. ORA-20022 card 204 is BLOCKED
                  C. ORA-20022 card 205 is EXPIRED
                  D. ORA-20023 card 206 is past its date, although its
                     status still says ACTIVE
                  E. ORA-20024 card 201 belongs to account 101, not 102
               3. ORA-20022, and account 103 keeps its 5700: the debit was
                  undone together with the refused row.
   SCREENSHOT  The trigger, and the errors.

   INTERVIEW
   It is a BEFORE INSERT row trigger. WHEN skips rows without a card. It
   checks three things: the status, the expiration date and the account.
   RAISE_APPLICATION_ERROR stops the insert, whatever program sent it.
   ===================================================================== */
PROMPT
PROMPT ===== Q3: TRIGGER trg_check_card =====
SET ECHO ON

CREATE OR REPLACE TRIGGER trg_check_card
BEFORE INSERT OR UPDATE OF Card_ID, Sender_Account_ID ON Transaction
FOR EACH ROW
WHEN (NEW.Card_ID IS NOT NULL)
DECLARE
  v_status  Card.Card_Status%TYPE;
  v_expires Card.Expiration_Date%TYPE;
  v_account Card.Account_ID%TYPE;
BEGIN
  SELECT Card_Status, Expiration_Date, Account_ID
  INTO   v_status, v_expires, v_account
  FROM   Card
  WHERE  Card_ID = :NEW.Card_ID;

  IF v_status <> 'ACTIVE' THEN
    RAISE_APPLICATION_ERROR(-20022, 'Card ' || :NEW.Card_ID || ' is ' || v_status);
  END IF;

  -- The card is valid until the end of its expiration day
  IF v_expires < TRUNC(SYSDATE) THEN
    RAISE_APPLICATION_ERROR(-20023, 'Card ' || :NEW.Card_ID || ' expired on '
                                    || TO_CHAR(v_expires, 'YYYY-MM-DD'));
  END IF;

  IF v_account <> :NEW.Sender_Account_ID THEN
    RAISE_APPLICATION_ERROR(-20024, 'Card ' || :NEW.Card_ID
                                    || ' does not belong to account ' || :NEW.Sender_Account_ID);
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20021, 'Card ' || :NEW.Card_ID || ' does not exist');
END;
/
SHOW ERRORS

/* Test 1. EXPECT 1 row created, twice */
INSERT INTO Transaction (Transaction_ID, Transaction_Type, Amount, Description, Sender_Account_ID, Card_ID)
VALUES (seq_transaction.NEXTVAL, 'WITHDRAWAL', 50, 'Valid card', 101, 201);

INSERT INTO Transaction (Transaction_ID, Transaction_Type, Amount, Description, Sender_Account_ID)
VALUES (seq_transaction.NEXTVAL, 'WITHDRAWAL', 50, 'No card', 101);

/* Test 2A. EXPECT ORA-20021 */
INSERT INTO Transaction (Transaction_ID, Transaction_Type, Amount, Sender_Account_ID, Card_ID)
VALUES (seq_transaction.NEXTVAL, 'WITHDRAWAL', 50, 101, 999);

/* Test 2B. EXPECT ORA-20022, blocked */
INSERT INTO Transaction (Transaction_ID, Transaction_Type, Amount, Sender_Account_ID, Card_ID)
VALUES (seq_transaction.NEXTVAL, 'WITHDRAWAL', 50, 103, 204);

/* Test 2C. EXPECT ORA-20022, expired by status */
INSERT INTO Transaction (Transaction_ID, Transaction_Type, Amount, Sender_Account_ID, Card_ID)
VALUES (seq_transaction.NEXTVAL, 'WITHDRAWAL', 50, 104, 205);

/* Test 2D. EXPECT ORA-20023, expired by date */
INSERT INTO Transaction (Transaction_ID, Transaction_Type, Amount, Sender_Account_ID, Card_ID)
VALUES (seq_transaction.NEXTVAL, 'WITHDRAWAL', 50, 105, 206);

/* Test 2E. EXPECT ORA-20024, wrong account */
INSERT INTO Transaction (Transaction_ID, Transaction_Type, Amount, Sender_Account_ID, Card_ID)
VALUES (seq_transaction.NEXTVAL, 'WITHDRAWAL', 50, 102, 201);

/* Remove the two rows of test 1 */
ROLLBACK;

/* Test 3. EXPECT ORA-20022, then balance 5700 */
EXECUTE transfer_money(103, 107, 100, 204);

SELECT Account_ID, Balance FROM Account WHERE Account_ID = 103;

SET ECHO OFF


/* =====================================================================
   Q4. TRIGGER: REMAINING BALANCE AND DEDUCTION FOR A NEW LOAN PAYMENT

   Runs before a payment is written. It locks the loan, calculates the
   remaining balance, and deducts the installment from the account.

   TEST        1. Three valid payments, then the rows and the balances.
               2. Seven payments that must be refused.
               3. INSERT ... SELECT, which shows the mutating table error.
   EXPECT      1. Loan 305: 8000 - 1000, so 7000 remains.
                  Loan 308: 1000 - 1000, so 0 remains (fully paid).
                  Loan 302: 4500 - 500, so 4000 remains, status LATE.
                  Account 106: 11000 - 1000 - 1000 = 9000.
                  Account 102: 7600 - 500 = 7100. The fee of 30 is stored
                  but not deducted.
               2. A. ORA-20031 loan 999 does not exist
                  B. ORA-20032 loan 306 is PENDING
                  C. ORA-20033 loan 301 does not belong to customer 2
                  D. ORA-20034 amount is zero
                  E. ORA-20035 more than the loan still needs
                  F. ORA-20036 account 104 is not owned by customer 1
                  G. ORA-20037 not enough balance in account 105
               3. ORA-04091
               The rows and balances after test 3 equal those of test 1.
   SCREENSHOT  The trigger, test 1 with both queries, and the errors.

   INTERVIEW
   It must be a BEFORE trigger, because only BEFORE can change :NEW, and
   Remaining_Balance is set there. The deduction is part of the same
   statement: if the insert fails, the deduction is undone too.
   A row trigger normally cannot read its own table (ORA-04091, mutating
   table). Oracle makes one exception: a BEFORE INSERT trigger on a single
   row INSERT ... VALUES. That is how payments are entered here.
   ===================================================================== */
PROMPT
PROMPT ===== Q4: TRIGGER trg_loan_payment =====
SET ECHO ON

/* IDs in the test data end at 414. ORA-00955 on a second run is harmless. */
CREATE SEQUENCE seq_payment START WITH 1000;

CREATE OR REPLACE TRIGGER trg_loan_payment
BEFORE INSERT ON Loan_Payment
FOR EACH ROW
DECLARE
  v_loan_amount Loan.Loan_Amount%TYPE;
  v_status      Loan.Approval_Status%TYPE;
  v_borrower    Loan.Customer_ID%TYPE;
  v_paid        NUMBER;
  v_remaining   NUMBER;
  v_balance     Account.Balance%TYPE;
BEGIN
  -- 1. Lock the loan, so two payments on it cannot be calculated together
  BEGIN
    SELECT Loan_Amount, Approval_Status, Customer_ID
    INTO   v_loan_amount, v_status, v_borrower
    FROM   Loan
    WHERE  Loan_ID = :NEW.Loan_ID
    FOR UPDATE;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20031, 'Loan does not exist');
  END;

  IF v_status <> 'APPROVED' THEN
    RAISE_APPLICATION_ERROR(-20032, 'The loan is ' || v_status || ', not APPROVED');
  END IF;

  -- 2. The payer is the borrower. If no customer is given, use the borrower
  :NEW.Customer_ID := NVL(:NEW.Customer_ID, v_borrower);
  IF :NEW.Customer_ID <> v_borrower THEN
    RAISE_APPLICATION_ERROR(-20033, 'The loan belongs to another customer');
  END IF;

  -- 3. Calculate the remaining balance
  IF :NEW.Payment_Amount IS NULL OR :NEW.Payment_Amount <= 0 THEN
    RAISE_APPLICATION_ERROR(-20034, 'The payment must be above 0');
  END IF;

  SELECT NVL(SUM(Payment_Amount), 0) INTO v_paid
  FROM   Loan_Payment
  WHERE  Loan_ID = :NEW.Loan_ID;

  v_remaining := v_loan_amount - v_paid;
  IF :NEW.Payment_Amount > v_remaining THEN
    RAISE_APPLICATION_ERROR(-20035, 'Only ' || v_remaining || ' remains on this loan');
  END IF;
  :NEW.Remaining_Balance := v_remaining - :NEW.Payment_Amount;

  -- 4. Lock the account. It must belong to the customer and have the money
  BEGIN
    SELECT a.Balance INTO v_balance
    FROM   Account a
    WHERE  a.Account_ID = :NEW.Account_ID
    AND    EXISTS (SELECT 1 FROM Customer_Account ca
                   WHERE  ca.Account_ID  = a.Account_ID
                   AND    ca.Customer_ID = v_borrower)
    FOR UPDATE;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20036, 'The account does not belong to this customer');
  END;

  IF v_balance < :NEW.Payment_Amount THEN
    RAISE_APPLICATION_ERROR(-20037, 'Not enough balance in the account');
  END IF;

  -- 5. Deduct the installment. This is the only place that does it
  UPDATE Account
  SET    Balance = Balance - :NEW.Payment_Amount
  WHERE  Account_ID = :NEW.Account_ID;

  -- 6. Fill the columns that were left empty
  IF :NEW.Payment_ID IS NULL THEN
    :NEW.Payment_ID := seq_payment.NEXTVAL;
  END IF;
  :NEW.Payment_Date := NVL(:NEW.Payment_Date, SYSDATE);
  IF TRUNC(:NEW.Payment_Date) > :NEW.Account_Cut_Off_Date THEN
    :NEW.Payment_Status := 'LATE';
  ELSE
    :NEW.Payment_Status := 'PAID';
  END IF;
END;
/
SHOW ERRORS

/* Before the payments */
SELECT Account_ID, Balance FROM Account WHERE Account_ID IN (102, 106) ORDER BY Account_ID;

/* Test 1. EXPECT 1 row created, three times */
INSERT INTO Loan_Payment (Loan_ID, Customer_ID, Account_ID, Payment_Amount, Account_Cut_Off_Date)
VALUES (305, 5, 106, 1000, TRUNC(SYSDATE) + 5);

INSERT INTO Loan_Payment (Loan_ID, Customer_ID, Account_ID, Payment_Amount, Account_Cut_Off_Date)
VALUES (308, 5, 106, 1000, TRUNC(SYSDATE) + 5);

INSERT INTO Loan_Payment (Loan_ID, Customer_ID, Account_ID, Payment_Amount, Late_Fee, Account_Cut_Off_Date)
VALUES (302, 2, 102, 500, 30, TRUNC(SYSDATE) - 10);

SELECT Loan_ID, Account_ID, Payment_Amount, Remaining_Balance, Payment_Status, Late_Fee
FROM   Loan_Payment WHERE Payment_ID >= 1000 ORDER BY Payment_ID;

SELECT Account_ID, Balance FROM Account WHERE Account_ID IN (102, 106) ORDER BY Account_ID;

/* Test 2A. EXPECT ORA-20031 */
INSERT INTO Loan_Payment (Loan_ID, Customer_ID, Account_ID, Payment_Amount, Account_Cut_Off_Date)
VALUES (999, 1, 101, 100, TRUNC(SYSDATE));

/* Test 2B. EXPECT ORA-20032 */
INSERT INTO Loan_Payment (Loan_ID, Customer_ID, Account_ID, Payment_Amount, Account_Cut_Off_Date)
VALUES (306, 6, 107, 100, TRUNC(SYSDATE));

/* Test 2C. EXPECT ORA-20033 */
INSERT INTO Loan_Payment (Loan_ID, Customer_ID, Account_ID, Payment_Amount, Account_Cut_Off_Date)
VALUES (301, 2, 102, 100, TRUNC(SYSDATE));

/* Test 2D. EXPECT ORA-20034 */
INSERT INTO Loan_Payment (Loan_ID, Customer_ID, Account_ID, Payment_Amount, Account_Cut_Off_Date)
VALUES (301, 1, 101, 0, TRUNC(SYSDATE));

/* Test 2E. EXPECT ORA-20035 */
INSERT INTO Loan_Payment (Loan_ID, Customer_ID, Account_ID, Payment_Amount, Account_Cut_Off_Date)
VALUES (301, 1, 101, 9001, TRUNC(SYSDATE));

/* Test 2F. EXPECT ORA-20036 */
INSERT INTO Loan_Payment (Loan_ID, Customer_ID, Account_ID, Payment_Amount, Account_Cut_Off_Date)
VALUES (301, 1, 104, 100, TRUNC(SYSDATE));

/* Test 2G. EXPECT ORA-20037 */
INSERT INTO Loan_Payment (Loan_ID, Customer_ID, Account_ID, Payment_Amount, Account_Cut_Off_Date)
VALUES (305, 5, 105, 6000, TRUNC(SYSDATE));

/* Test 3. EXPECT ORA-04091, mutating table */
INSERT INTO Loan_Payment (Loan_ID, Customer_ID, Account_ID, Payment_Amount, Account_Cut_Off_Date)
SELECT 301, 1, 101, 100, TRUNC(SYSDATE) FROM dual;

/* EXPECT the same three rows and the same balances as in test 1 */
SELECT Loan_ID, Account_ID, Payment_Amount, Remaining_Balance, Payment_Status, Late_Fee
FROM   Loan_Payment WHERE Payment_ID >= 1000 ORDER BY Payment_ID;

SELECT Account_ID, Balance FROM Account WHERE Account_ID IN (102, 106) ORDER BY Account_ID;

/* Undo the test payments */
ROLLBACK;

SET ECHO OFF


/* =====================================================================
   Q5. VIEW OVER THREE TABLES, AND A TRIGGER TO INSERT THROUGH IT

   NO DOUBLE DEDUCTION
   The INSTEAD OF trigger only passes the payment on to Loan_Payment.
   That insert fires trg_loan_payment (Q4), which calculates and deducts.
   If the view trigger also deducted, the account would be charged twice.

       INSERT INTO v_loan_payments
         -> trg_v_loan_payments   passes the row on, deducts nothing
            -> INSERT INTO Loan_Payment
               -> trg_loan_payment   calculates, and deducts once

   TEST        1. The view, for customer 1.
               2. One payment of 1000 through the view, on loan 301.
               3. Two payments in one INSERT ... SELECT through the view.
               4. Two payments that must be refused.
   EXPECT      1. The 3 payments of loan 301.
               2. One new row with 8000 remaining (9000 - 1000).
                  Account 101 goes from 14550 to 13550. DEDUCTED is 1000,
                  not 2000: one deduction.
               3. "2 rows created.", with 7900 and 7700 remaining, and
                  account 101 at 13250.
               4. A. ORA-20035 more than the loan still needs
                  B. ORA-20037 not enough balance in account 105
                  Account 101 is still 13250 and account 105 still 5600.
   SCREENSHOT  The view, its trigger, and test 2 with the balances.

   INTERVIEW
   A view that joins three tables cannot take an insert directly, because
   Oracle does not know which table should get the row. The INSTEAD OF
   trigger answers that: it runs in place of the insert and sends the
   payment to Loan_Payment. The deduction happens once, in the Q4 trigger,
   so it is the same whether a payment comes from the view or the table.
   ===================================================================== */
PROMPT
PROMPT ===== Q5: VIEW v_loan_payments AND ITS TRIGGER =====
SET ECHO ON

CREATE OR REPLACE VIEW v_loan_payments AS
SELECT c.Customer_ID,
       c.First_Name || ' ' || c.Last_Name AS full_name,
       l.Loan_ID, l.Loan_Amount,
       p.Payment_ID, p.Account_ID, p.Payment_Date, p.Payment_Amount,
       p.Remaining_Balance, p.Payment_Status, p.Late_Fee, p.Account_Cut_Off_Date
FROM   Customer c
JOIN   Loan l         ON l.Customer_ID = c.Customer_ID
JOIN   Loan_Payment p ON p.Loan_ID = l.Loan_ID;

CREATE OR REPLACE TRIGGER trg_v_loan_payments
INSTEAD OF INSERT ON v_loan_payments
FOR EACH ROW
BEGIN
  -- Only insert. trg_loan_payment calculates Remaining_Balance and
  -- Payment_Status, and deducts the payment from the account
  INSERT INTO Loan_Payment (Payment_ID, Loan_ID, Customer_ID, Account_ID,
                            Payment_Date, Payment_Amount, Late_Fee,
                            Account_Cut_Off_Date)
  VALUES (:NEW.Payment_ID, :NEW.Loan_ID, :NEW.Customer_ID, :NEW.Account_ID,
          :NEW.Payment_Date, :NEW.Payment_Amount, :NEW.Late_Fee,
          :NEW.Account_Cut_Off_Date);
END;
/
SHOW ERRORS

/* Test 1. The view */
SELECT Customer_ID, full_name, Loan_ID, Loan_Amount, Payment_ID, Payment_Date,
       Payment_Amount, Remaining_Balance, Payment_Status
FROM   v_loan_payments WHERE Customer_ID = 1 ORDER BY Payment_ID;

/* Test 2. One payment through the view: before, insert, after */
SELECT Account_ID, Balance FROM Account WHERE Account_ID = 101;

INSERT INTO v_loan_payments (Customer_ID, Loan_ID, Account_ID, Payment_Amount, Account_Cut_Off_Date)
VALUES (1, 301, 101, 1000, TRUNC(SYSDATE) + 5);

SELECT Customer_ID, full_name, Loan_ID, Payment_Amount, Remaining_Balance, Payment_Status
FROM   v_loan_payments WHERE Payment_ID >= 1000 ORDER BY Payment_ID;

/* EXPECT balance 13550 and deducted 1000, not 2000 */
SELECT Account_ID, Balance, 14550 - Balance AS deducted FROM Account WHERE Account_ID = 101;

/* Test 3. Two payments in one statement. EXPECT 2 rows created */
INSERT INTO v_loan_payments (Customer_ID, Loan_ID, Account_ID, Payment_Amount, Account_Cut_Off_Date)
SELECT 1, 301, 101, 100 * LEVEL, TRUNC(SYSDATE) + 5 FROM dual CONNECT BY LEVEL <= 2;

SELECT Customer_ID, full_name, Loan_ID, Payment_Amount, Remaining_Balance, Payment_Status
FROM   v_loan_payments WHERE Payment_ID >= 1000 ORDER BY Payment_ID;

/* Test 4A. EXPECT ORA-20035 */
INSERT INTO v_loan_payments (Customer_ID, Loan_ID, Account_ID, Payment_Amount, Account_Cut_Off_Date)
VALUES (1, 301, 101, 9000, TRUNC(SYSDATE) + 5);

/* Test 4B. EXPECT ORA-20037 */
INSERT INTO v_loan_payments (Customer_ID, Loan_ID, Account_ID, Payment_Amount, Account_Cut_Off_Date)
VALUES (5, 305, 105, 6000, TRUNC(SYSDATE) + 5);

/* EXPECT 13250 and 5600 */
SELECT Account_ID, Balance FROM Account WHERE Account_ID IN (101, 105) ORDER BY Account_ID;

/* Undo the test payments */
ROLLBACK;

SET ECHO OFF


/* =====================================================================
   FINAL CHECK

   EXPECT      8 objects of Q1 to Q5, all VALID.
               Accounts 101, 102, 103, 105 and 106 at 14550, 7600, 5700,
               5600 and 11000, as before the tests.
   SCREENSHOT  Both.
   ===================================================================== */
PROMPT
PROMPT ===== FINAL CHECK =====
SET ECHO ON

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('NET_BALANCE', 'TRANSFER_MONEY', 'TRG_CHECK_CARD',
                       'TRG_LOAN_PAYMENT', 'V_LOAN_PAYMENTS',
                       'TRG_V_LOAN_PAYMENTS', 'SEQ_TRANSACTION', 'SEQ_PAYMENT')
ORDER  BY object_type, object_name;

SELECT Account_ID, Balance FROM Account
WHERE  Account_ID IN (101, 102, 103, 105, 106) ORDER BY Account_ID;

SET ECHO OFF
SPOOL OFF
SET DEFINE ON
PROMPT
PROMPT Finished. The real output is in part2_plsql_output.txt.


/* =====================================================================
   RESET. Only to remove the objects of this script.
   Run as homeworku. Remove the leading "--".

   --  DROP VIEW v_loan_payments;
   --  DROP TRIGGER trg_loan_payment;
   --  DROP TRIGGER trg_check_card;
   --  DROP PROCEDURE transfer_money;
   --  DROP FUNCTION net_balance;
   --  DROP SEQUENCE seq_payment;
   --  DROP SEQUENCE seq_transaction;
   ===================================================================== */
