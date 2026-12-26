/* =====================================================================
   DB2 PROJECT 2026-2027 - PART 1: Q10 (SCHEMA AND TEST DATA), Q9 (BACKUP)
   Target: Oracle 11g XE 11.2.0.2 on Windows. Run in SQL*Plus.

   BEFORE  Run part1_admin_q1_q8.sql first. It creates homeworku.
   ORDER   Q10 comes before Q9, otherwise the backup would be empty.

   HOW TO RUN
     1. Close SQL Developer. homeworku may have only 2 sessions.
     2. Open cmd and run:
          cd C:\Users\d1Ab\Downloads
          sqlplus homeworku
     3. Type the homeworku password, then run:
          @part1_schema_q9_q10.sql
     4. When it finishes, type EXIT and follow section 5 (Q9, backup).
     The real output is saved in part1_schema_output.txt, same folder.
     The script stops at the first error while it builds and loads.
     To run it again, use the RESET block at the end of the file first.

   No SYSDBA and no restart are needed.

   DECISIONS TO STATE IN THE REPORT
     Names      All table and column names are the ones in the ERD.
     Keys       Customer_Account has the primary key (Customer_ID,
                Account_ID), because the ERD gives it only two FKs.
     Added      Branch_Code and Account_Number are UNIQUE. The ERD does
                not ask for this, but a repeated number makes no sense.
     Share      Ownership_Share is a fraction: 0.6 means 60 percent.
     Term       Loan term is in months. Interest_Rate is a yearly percent.
     Remaining  Remaining_Balance = Loan_Amount - all payments so far.
                Interest and late fees are not included.
     Cut-off    Account_Cut_Off_Date is the due date of the installment.
                A payment after it is LATE and has a fee.
     Sender     Sender_Account_ID is mandatory in the ERD. For DEPOSIT and
                WITHDRAWAL it holds the account concerned, and the receiver
                is empty. A TRANSFER goes to an internal account or to an
                external customer, never both.
     Accounts   Every customer has at least one account (the ERD correction
                of 24/12). A foreign key cannot enforce "at least one", so
                check 4 of section 3 verifies it.
   ===================================================================== */

SET ECHO OFF
SET DEFINE OFF
SET LINESIZE 160
SET PAGESIZE 100
SET TRIMSPOOL ON
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
ALTER SESSION SET NLS_DATE_FORMAT = 'YYYY-MM-DD';

/* Stops the script if the wrong user is connected */
BEGIN
  IF USER <> 'HOMEWORKU' THEN
    RAISE_APPLICATION_ERROR(-20001, 'Connect as homeworku, not as ' || USER);
  END IF;
END;
/

SPOOL part1_schema_output.txt
SHOW USER


/* =====================================================================
   1. Q10: THE 10 TABLES                                     [homeworku]

   Parents are created before children, because a foreign key can only
   point to a table that already exists.

   EXPECT      "Table created." 10 times.
   SCREENSHOT  Two or three CREATE TABLE statements, and the list of
               tables and constraints that follows them.

   INTERVIEW
   I built the tables from the ERD, parents first and then children.
   Primary keys identify rows, foreign keys link tables, and CHECK
   constraints refuse invalid values such as an unknown transaction type.
   ===================================================================== */
PROMPT
PROMPT ===== Q10: CREATE THE TABLES =====
SET ECHO ON

CREATE TABLE Branch (
  Branch_ID    NUMBER(6)      CONSTRAINT pk_branch PRIMARY KEY,
  Branch_Code  VARCHAR2(10)   NOT NULL CONSTRAINT uq_branch_code UNIQUE,
  Address      VARCHAR2(100)  NOT NULL,
  Phone        VARCHAR2(20)
);

CREATE TABLE Employee (
  Employee_ID  NUMBER(6)     CONSTRAINT pk_employee PRIMARY KEY,
  First_Name   VARCHAR2(30)  NOT NULL,
  Last_Name    VARCHAR2(30)  NOT NULL,
  Position     VARCHAR2(30)  NOT NULL,
  Branch_ID    NUMBER(6)     NOT NULL
    CONSTRAINT fk_employee_branch REFERENCES Branch (Branch_ID)
);

CREATE TABLE Customer (
  Customer_ID    NUMBER(6)     CONSTRAINT pk_customer PRIMARY KEY,
  First_Name     VARCHAR2(30)  NOT NULL,
  Last_Name      VARCHAR2(30)  NOT NULL,
  Date_of_Birth  DATE          NOT NULL,
  Address        VARCHAR2(100),
  Phone          VARCHAR2(20),
  Email          VARCHAR2(60)
);

CREATE TABLE Account (
  Account_ID      NUMBER(6)     CONSTRAINT pk_account PRIMARY KEY,
  Account_Number  VARCHAR2(20)  NOT NULL CONSTRAINT uq_account_number UNIQUE,
  Account_Type    VARCHAR2(10)  NOT NULL
    CONSTRAINT ck_account_type
    CHECK (Account_Type IN ('CHECKING', 'SAVINGS', 'BUSINESS')),
  Balance         NUMBER(14,2)  DEFAULT 0 NOT NULL
    CONSTRAINT ck_account_balance CHECK (Balance >= 0),
  Opening_Date    DATE          DEFAULT SYSDATE NOT NULL,
  Branch_ID       NUMBER(6)     NOT NULL
    CONSTRAINT fk_account_branch REFERENCES Branch (Branch_ID)
);

CREATE TABLE Customer_Account (
  Customer_ID      NUMBER(6)
    CONSTRAINT fk_custacc_customer REFERENCES Customer (Customer_ID),
  Account_ID       NUMBER(6)
    CONSTRAINT fk_custacc_account REFERENCES Account (Account_ID),
  Ownership_Share  NUMBER(5,4)  DEFAULT 1 NOT NULL
    CONSTRAINT ck_custacc_share
    CHECK (Ownership_Share > 0 AND Ownership_Share <= 1),
  CONSTRAINT pk_customer_account PRIMARY KEY (Customer_ID, Account_ID)
);

CREATE TABLE Card (
  Card_ID          NUMBER(6)     CONSTRAINT pk_card PRIMARY KEY,
  Card_Number      VARCHAR2(16)  NOT NULL CONSTRAINT uq_card_number UNIQUE,
  Card_Type        VARCHAR2(10)  NOT NULL
    CONSTRAINT ck_card_type CHECK (Card_Type IN ('DEBIT', 'CREDIT')),
  Expiration_Date  DATE          NOT NULL,
  CVV_Code         VARCHAR2(3)   NOT NULL,
  Issue_Date       DATE          NOT NULL,
  Card_Status      VARCHAR2(10)  DEFAULT 'ACTIVE' NOT NULL
    CONSTRAINT ck_card_status
    CHECK (Card_Status IN ('ACTIVE', 'BLOCKED', 'EXPIRED')),
  Account_ID       NUMBER(6)     NOT NULL
    CONSTRAINT fk_card_account REFERENCES Account (Account_ID),
  Customer_ID      NUMBER(6)     NOT NULL
    CONSTRAINT fk_card_customer REFERENCES Customer (Customer_ID),
  CONSTRAINT ck_card_dates CHECK (Expiration_Date > Issue_Date)
);

CREATE TABLE Loan (
  Loan_ID           NUMBER(6)     CONSTRAINT pk_loan PRIMARY KEY,
  Loan_Amount       NUMBER(14,2)  NOT NULL
    CONSTRAINT ck_loan_amount CHECK (Loan_Amount > 0),
  Interest_Rate     NUMBER(5,2)   NOT NULL
    CONSTRAINT ck_loan_rate CHECK (Interest_Rate >= 0),
  Term              NUMBER(3)     NOT NULL
    CONSTRAINT ck_loan_term CHECK (Term > 0),
  Application_Date  DATE          DEFAULT SYSDATE NOT NULL,
  Approval_Status   VARCHAR2(10)  DEFAULT 'PENDING' NOT NULL
    CONSTRAINT ck_loan_status
    CHECK (Approval_Status IN ('PENDING', 'APPROVED', 'REJECTED')),
  Customer_ID       NUMBER(6)     NOT NULL
    CONSTRAINT fk_loan_customer REFERENCES Customer (Customer_ID)
);

CREATE TABLE Loan_Payment (
  Payment_ID            NUMBER(6)     CONSTRAINT pk_loan_payment PRIMARY KEY,
  Loan_ID               NUMBER(6)     NOT NULL
    CONSTRAINT fk_payment_loan REFERENCES Loan (Loan_ID),
  Customer_ID           NUMBER(6)     NOT NULL
    CONSTRAINT fk_payment_customer REFERENCES Customer (Customer_ID),
  Account_ID            NUMBER(6)     NOT NULL
    CONSTRAINT fk_payment_account REFERENCES Account (Account_ID),
  Payment_Date          DATE          DEFAULT SYSDATE NOT NULL,
  Payment_Amount        NUMBER(14,2)  NOT NULL
    CONSTRAINT ck_payment_amount CHECK (Payment_Amount > 0),
  Remaining_Balance     NUMBER(14,2)  NOT NULL
    CONSTRAINT ck_payment_remaining CHECK (Remaining_Balance >= 0),
  Payment_Status        VARCHAR2(10)  DEFAULT 'PAID' NOT NULL
    CONSTRAINT ck_payment_status CHECK (Payment_Status IN ('PAID', 'LATE')),
  Late_Fee              NUMBER(10,2)
    CONSTRAINT ck_payment_fee CHECK (Late_Fee >= 0),
  Account_Cut_Off_Date  DATE          NOT NULL
);

CREATE TABLE External_Customer (
  ECustomer_ID    NUMBER(6)     CONSTRAINT pk_external_customer PRIMARY KEY,
  First_Name      VARCHAR2(30)  NOT NULL,
  Last_Name       VARCHAR2(30)  NOT NULL,
  Bank_Name       VARCHAR2(60)  NOT NULL,
  IBAN_Number     VARCHAR2(34)  NOT NULL,
  Account_Number  VARCHAR2(20)  NOT NULL
);

CREATE TABLE Transaction (
  Transaction_ID       NUMBER(8)     CONSTRAINT pk_transaction PRIMARY KEY,
  Transaction_Date     DATE          DEFAULT SYSDATE NOT NULL,
  Transaction_Type     VARCHAR2(10)  NOT NULL
    CONSTRAINT ck_trans_type
    CHECK (Transaction_Type IN ('WITHDRAWAL', 'TRANSFER', 'DEPOSIT')),
  Amount               NUMBER(14,2)  NOT NULL
    CONSTRAINT ck_trans_amount CHECK (Amount > 0),
  Description          VARCHAR2(200),
  Sender_Account_ID    NUMBER(6)     NOT NULL
    CONSTRAINT fk_trans_sender REFERENCES Account (Account_ID),
  Receiver_Account_ID  NUMBER(6)
    CONSTRAINT fk_trans_receiver REFERENCES Account (Account_ID),
  ECustomer_ID         NUMBER(6)
    CONSTRAINT fk_trans_ecustomer REFERENCES External_Customer (ECustomer_ID),
  Card_ID              NUMBER(6)
    CONSTRAINT fk_trans_card REFERENCES Card (Card_ID),
  Employee_ID          NUMBER(6)
    CONSTRAINT fk_trans_employee REFERENCES Employee (Employee_ID),
  CONSTRAINT ck_trans_accounts CHECK (Receiver_Account_ID <> Sender_Account_ID),
  CONSTRAINT ck_trans_target CHECK (
       (Transaction_Type = 'TRANSFER'
        AND Receiver_Account_ID IS NOT NULL AND ECustomer_ID IS NULL)
    OR (Transaction_Type = 'TRANSFER'
        AND Receiver_Account_ID IS NULL AND ECustomer_ID IS NOT NULL)
    OR (Transaction_Type IN ('WITHDRAWAL', 'DEPOSIT')
        AND Receiver_Account_ID IS NULL AND ECustomer_ID IS NULL))
);

SET ECHO OFF
PROMPT
PROMPT ===== Q10: TABLES AND CONSTRAINTS =====
SET ECHO ON

/* EXPECT 10 rows, all in HOMEWORKTS */
COLUMN table_name FORMAT A20
SELECT table_name, tablespace_name FROM user_tables ORDER BY table_name;

/* EXPECT a primary key for each table. CHECKS includes the NOT NULLs. */
SELECT table_name,
       SUM(DECODE(constraint_type, 'P', 1, 0)) AS primary_keys,
       SUM(DECODE(constraint_type, 'R', 1, 0)) AS foreign_keys,
       SUM(DECODE(constraint_type, 'U', 1, 0)) AS uniques,
       SUM(DECODE(constraint_type, 'C', 1, 0)) AS checks
FROM   user_constraints
GROUP  BY table_name
ORDER  BY table_name;

/* EXPECT 15 foreign keys */
COLUMN fk_name      FORMAT A22
COLUMN child_table  FORMAT A18
COLUMN child_column FORMAT A20
COLUMN parent_table FORMAT A18
SELECT c.constraint_name AS fk_name, c.table_name AS child_table,
       cc.column_name AS child_column, p.table_name AS parent_table
FROM   user_constraints c
JOIN   user_cons_columns cc ON cc.constraint_name = c.constraint_name
JOIN   user_constraints p   ON p.constraint_name  = c.r_constraint_name
WHERE  c.constraint_type = 'R'
ORDER  BY c.table_name, c.constraint_name;

SET ECHO OFF


/* =====================================================================
   2. Q10: TEST DATA                                         [homeworku]

   All people, numbers and banks are invented.

   What the data is for
     Accounts 101 and 102     transfers and the deadlock (Part 2, Q2, Q11)
     Accounts 103, 105, 110   shared accounts (Part 2, Q1)
     Cards 201, 202, 203, 207 valid (Part 2, Q3)
     Cards 204, 208           blocked
     Card 205                 expired, and its status says EXPIRED
     Card 206                 expired by date, but its status is still ACTIVE
     Loans 301, 302, 303, 308 partly paid
     Loan 304                 fully paid
     Loan 305                 approved, nothing paid yet
     Loans 306, 307           pending and rejected, so nothing is owed
     Payments 403, 405, 406, 408, 410, 412   late, with fees (Part 2, Q10)
     Payment 409              fee of 0, so it must not count as late
     Transaction 517          deposit of 15000 into account 110, an
                              increase above 10,000 (Part 2, Q7)

   Balances are consistent: each one equals its deposits and incoming
   transfers, minus withdrawals, outgoing transfers and loan payments.

   EXPECT      "1 row created." for each row, then "Commit complete."
   ===================================================================== */
PROMPT
PROMPT ===== Q10: TEST DATA =====
SET ECHO ON

/* Branch 4 has no accounts and no employees, which the ERD allows */
INSERT INTO Branch VALUES (1, 'DAM01', 'Baghdad Street, Damascus', '011-5550101');
INSERT INTO Branch VALUES (2, 'DAM02', 'Mezzeh Highway, Damascus', '011-5550102');
INSERT INTO Branch VALUES (3, 'ALP01', 'Faisal Street, Aleppo', '021-5550103');
INSERT INTO Branch VALUES (4, 'HMS01', 'Hamra Street, Homs', '031-5550104');

INSERT INTO Employee VALUES (1, 'Majd', 'Sabbagh', 'Branch Manager', 1);
INSERT INTO Employee VALUES (2, 'Dima', 'Qassem', 'Teller', 1);
INSERT INTO Employee VALUES (3, 'Wael', 'Hamdan', 'Teller', 2);
INSERT INTO Employee VALUES (4, 'Salma', 'Barakat', 'Loan Officer', 2);
INSERT INTO Employee VALUES (5, 'Ziad', 'Obeid', 'Teller', 3);

INSERT INTO Customer VALUES (1, 'Omar', 'Haddad', DATE '1985-04-12', 'Malki, Damascus', '0930000001', 'omar.haddad@example.com');
INSERT INTO Customer VALUES (2, 'Lina', 'Khoury', DATE '1990-09-23', 'Bab Touma, Damascus', '0930000002', 'lina.khoury@example.com');
INSERT INTO Customer VALUES (3, 'Sami', 'Nassar', DATE '1978-01-30', 'Mezzeh, Damascus', '0930000003', 'sami.nassar@example.com');
INSERT INTO Customer VALUES (4, 'Rana', 'Saleh', DATE '1995-06-17', 'Kafr Sousa, Damascus', '0930000004', 'rana.saleh@example.com');
INSERT INTO Customer VALUES (5, 'Fadi', 'Aswad', DATE '1988-11-05', 'Aziziyeh, Aleppo', '0930000005', 'fadi.aswad@example.com');
INSERT INTO Customer VALUES (6, 'Hala', 'Mansour', DATE '1992-03-08', 'Furqan, Aleppo', '0930000006', 'hala.mansour@example.com');
INSERT INTO Customer VALUES (7, 'Karim', 'Darwish', DATE '1983-07-21', 'Muhajirin, Damascus', '0930000007', 'karim.darwish@example.com');
INSERT INTO Customer VALUES (8, 'Nour', 'Shami', DATE '1999-12-02', 'Shaalan, Damascus', '0930000008', 'nour.shami@example.com');

INSERT INTO Account VALUES (101, 'ACC-000101', 'CHECKING', 14550, DATE '2024-01-10', 1);
INSERT INTO Account VALUES (102, 'ACC-000102', 'CHECKING',  7600, DATE '2024-02-15', 1);
INSERT INTO Account VALUES (103, 'ACC-000103', 'SAVINGS',   5700, DATE '2024-03-01', 1);
INSERT INTO Account VALUES (104, 'ACC-000104', 'CHECKING', 20500, DATE '2024-05-20', 2);
INSERT INTO Account VALUES (105, 'ACC-000105', 'SAVINGS',   5600, DATE '2024-06-11', 2);
INSERT INTO Account VALUES (106, 'ACC-000106', 'CHECKING', 11000, DATE '2024-09-02', 3);
INSERT INTO Account VALUES (107, 'ACC-000107', 'CHECKING',  2275, DATE '2025-01-15', 3);
INSERT INTO Account VALUES (108, 'ACC-000108', 'CHECKING',  1250, DATE '2025-02-10', 2);
INSERT INTO Account VALUES (109, 'ACC-000109', 'SAVINGS',   1300, DATE '2025-03-05', 1);
INSERT INTO Account VALUES (110, 'ACC-000110', 'BUSINESS', 33000, DATE '2025-04-22', 3);

/* Shares of one account must add up to 1 */
INSERT INTO Customer_Account VALUES (1, 101, 1);
INSERT INTO Customer_Account VALUES (2, 102, 1);
INSERT INTO Customer_Account VALUES (1, 103, 0.6);
INSERT INTO Customer_Account VALUES (2, 103, 0.4);
INSERT INTO Customer_Account VALUES (3, 104, 1);
INSERT INTO Customer_Account VALUES (4, 105, 0.5);
INSERT INTO Customer_Account VALUES (5, 105, 0.5);
INSERT INTO Customer_Account VALUES (5, 106, 1);
INSERT INTO Customer_Account VALUES (6, 107, 1);
INSERT INTO Customer_Account VALUES (7, 108, 1);
INSERT INTO Customer_Account VALUES (8, 109, 1);
INSERT INTO Customer_Account VALUES (6, 110, 0.5);
INSERT INTO Customer_Account VALUES (7, 110, 0.3);
INSERT INTO Customer_Account VALUES (8, 110, 0.2);

/* ID, number, type, expiration, CVV, issue, status, account, customer */
INSERT INTO Card VALUES (201, '4000000000000201', 'DEBIT',  DATE '2029-06-30', '111', DATE '2025-06-15', 'ACTIVE',  101, 1);
INSERT INTO Card VALUES (202, '4000000000000202', 'DEBIT',  DATE '2028-12-31', '222', DATE '2024-12-10', 'ACTIVE',  102, 2);
INSERT INTO Card VALUES (203, '4000000000000203', 'DEBIT',  DATE '2029-03-31', '333', DATE '2025-03-12', 'ACTIVE',  103, 1);
INSERT INTO Card VALUES (204, '4000000000000204', 'DEBIT',  DATE '2028-09-30', '444', DATE '2024-09-18', 'BLOCKED', 103, 2);
INSERT INTO Card VALUES (205, '4000000000000205', 'DEBIT',  DATE '2025-08-31', '555', DATE '2024-08-20', 'EXPIRED', 104, 3);
INSERT INTO Card VALUES (206, '4000000000000206', 'DEBIT',  DATE '2026-05-31', '666', DATE '2024-07-01', 'ACTIVE',  105, 4);
INSERT INTO Card VALUES (207, '4000000000000207', 'CREDIT', DATE '2030-01-31', '777', DATE '2026-01-14', 'ACTIVE',  106, 5);
INSERT INTO Card VALUES (208, '4000000000000208', 'DEBIT',  DATE '2029-02-28', '888', DATE '2025-02-05', 'BLOCKED', 107, 6);

/* ID, amount, yearly rate, months, application date, status, customer */
INSERT INTO Loan VALUES (301, 12000, 5.5, 24, DATE '2026-07-20', 'APPROVED', 1);
INSERT INTO Loan VALUES (302,  6000, 6,   12, DATE '2026-07-25', 'APPROVED', 2);
INSERT INTO Loan VALUES (303, 20000, 5,   36, DATE '2026-06-28', 'APPROVED', 3);
INSERT INTO Loan VALUES (304,  5000, 7,    6, DATE '2026-05-15', 'APPROVED', 4);
INSERT INTO Loan VALUES (305,  8000, 6.5, 18, DATE '2026-11-20', 'APPROVED', 5);
INSERT INTO Loan VALUES (306, 15000, 5.5, 36, DATE '2026-12-15', 'PENDING',  6);
INSERT INTO Loan VALUES (307, 10000, 8,   24, DATE '2026-10-05', 'REJECTED', 7);
INSERT INTO Loan VALUES (308,  3000, 6,    6, DATE '2026-09-01', 'APPROVED', 5);

/* ID, loan, customer, account, paid on, amount, remaining, status, fee, due */
INSERT INTO Loan_Payment VALUES (401, 301, 1, 101, DATE '2026-09-01', 1000, 11000, 'PAID', NULL, DATE '2026-09-05');
INSERT INTO Loan_Payment VALUES (402, 301, 1, 101, DATE '2026-10-04', 1000, 10000, 'PAID', NULL, DATE '2026-10-05');
INSERT INTO Loan_Payment VALUES (403, 301, 1, 103, DATE '2026-11-12', 1000,  9000, 'LATE',   25, DATE '2026-11-05');
INSERT INTO Loan_Payment VALUES (404, 302, 2, 102, DATE '2026-09-09',  500,  5500, 'PAID', NULL, DATE '2026-09-10');
INSERT INTO Loan_Payment VALUES (405, 302, 2, 102, DATE '2026-10-18',  500,  5000, 'LATE',   40, DATE '2026-10-10');
INSERT INTO Loan_Payment VALUES (406, 302, 2, 102, DATE '2026-11-25',  500,  4500, 'LATE',   60, DATE '2026-11-10');
INSERT INTO Loan_Payment VALUES (407, 303, 3, 104, DATE '2026-08-14',  800, 19200, 'PAID', NULL, DATE '2026-08-15');
INSERT INTO Loan_Payment VALUES (408, 303, 3, 104, DATE '2026-09-20',  800, 18400, 'LATE',   50, DATE '2026-09-15');
INSERT INTO Loan_Payment VALUES (409, 303, 3, 104, DATE '2026-10-15',  800, 17600, 'PAID',    0, DATE '2026-10-15');
INSERT INTO Loan_Payment VALUES (410, 303, 3, 104, DATE '2026-11-28',  800, 16800, 'LATE',   75, DATE '2026-11-15');
INSERT INTO Loan_Payment VALUES (411, 304, 4, 105, DATE '2026-07-01', 2500,  2500, 'PAID', NULL, DATE '2026-07-01');
INSERT INTO Loan_Payment VALUES (412, 304, 4, 105, DATE '2026-08-06', 2500,     0, 'LATE',   15, DATE '2026-08-01');
INSERT INTO Loan_Payment VALUES (413, 308, 5, 106, DATE '2026-10-20', 1000,  2000, 'PAID', NULL, DATE '2026-10-20');
INSERT INTO Loan_Payment VALUES (414, 308, 5, 106, DATE '2026-11-19', 1000,  1000, 'PAID', NULL, DATE '2026-11-20');

INSERT INTO External_Customer VALUES (1, 'Tarek', 'Zein', 'Example Bank Amman', 'TEST00EXTERNAL0000000001', 'EXT-0001');
INSERT INTO External_Customer VALUES (2, 'Maya', 'Fares', 'Example Bank Beirut', 'TEST00EXTERNAL0000000002', 'EXT-0002');
INSERT INTO External_Customer VALUES (3, 'Bassel', 'Rifai', 'Example Bank Dubai', 'TEST00EXTERNAL0000000003', 'EXT-0003');

/* ID, date, type, amount, description,
   sender, receiver, external customer, card, employee */
INSERT INTO Transaction VALUES (501, DATE '2024-01-10', 'DEPOSIT',     5000, 'Opening deposit', 101, NULL, NULL, NULL, 2);
INSERT INTO Transaction VALUES (502, DATE '2024-02-15', 'DEPOSIT',     3000, 'Opening deposit', 102, NULL, NULL, NULL, 2);
INSERT INTO Transaction VALUES (503, DATE '2024-03-01', 'DEPOSIT',     8000, 'Opening deposit', 103, NULL, NULL, NULL, 2);
INSERT INTO Transaction VALUES (504, DATE '2024-05-20', 'DEPOSIT',     4000, 'Opening deposit', 104, NULL, NULL, NULL, 3);
INSERT INTO Transaction VALUES (505, DATE '2024-06-11', 'DEPOSIT',     6000, 'Opening deposit', 105, NULL, NULL, NULL, 3);
INSERT INTO Transaction VALUES (506, DATE '2024-09-02', 'DEPOSIT',     2500, 'Opening deposit', 106, NULL, NULL, NULL, 5);
INSERT INTO Transaction VALUES (507, DATE '2025-01-15', 'DEPOSIT',     1500, 'Opening deposit', 107, NULL, NULL, NULL, 5);
INSERT INTO Transaction VALUES (508, DATE '2025-02-10', 'DEPOSIT',      900, 'Opening deposit', 108, NULL, NULL, NULL, 3);
INSERT INTO Transaction VALUES (509, DATE '2025-03-05', 'DEPOSIT',      700, 'Opening deposit', 109, NULL, NULL, NULL, 2);
INSERT INTO Transaction VALUES (510, DATE '2025-04-22', 'DEPOSIT',    20000, 'Opening deposit', 110, NULL, NULL, NULL, 5);
INSERT INTO Transaction VALUES (511, DATE '2026-08-03', 'DEPOSIT',    12000, 'Loan 301 paid out', 101, NULL, NULL, NULL, 4);
INSERT INTO Transaction VALUES (512, DATE '2026-08-05', 'DEPOSIT',     6000, 'Loan 302 paid out', 102, NULL, NULL, NULL, 4);
INSERT INTO Transaction VALUES (513, DATE '2026-07-10', 'DEPOSIT',    20000, 'Loan 303 paid out', 104, NULL, NULL, NULL, 4);
INSERT INTO Transaction VALUES (514, DATE '2026-06-01', 'DEPOSIT',     5000, 'Loan 304 paid out', 105, NULL, NULL, NULL, 4);
INSERT INTO Transaction VALUES (515, DATE '2026-12-01', 'DEPOSIT',     8000, 'Loan 305 paid out', 106, NULL, NULL, NULL, 4);
INSERT INTO Transaction VALUES (516, DATE '2026-09-15', 'DEPOSIT',     3000, 'Loan 308 paid out', 106, NULL, NULL, NULL, 4);
INSERT INTO Transaction VALUES (517, DATE '2026-12-10', 'DEPOSIT',    15000, 'Large cash deposit', 110, NULL, NULL, NULL, 5);
INSERT INTO Transaction VALUES (518, DATE '2026-11-03', 'WITHDRAWAL',   200, 'ATM withdrawal', 101, NULL, NULL, 201, NULL);
INSERT INTO Transaction VALUES (519, DATE '2026-11-08', 'WITHDRAWAL',   150, 'ATM withdrawal', 102, NULL, NULL, 202, NULL);
INSERT INTO Transaction VALUES (520, DATE '2025-03-14', 'WITHDRAWAL',   300, 'ATM withdrawal before the card expired', 104, NULL, NULL, 205, NULL);
INSERT INTO Transaction VALUES (521, DATE '2026-03-20', 'WITHDRAWAL',   400, 'ATM withdrawal before the card expired', 105, NULL, NULL, 206, NULL);
INSERT INTO Transaction VALUES (522, DATE '2026-11-15', 'TRANSFER',     250, 'Internal transfer', 101, 102, NULL, NULL, 2);
INSERT INTO Transaction VALUES (523, DATE '2026-10-07', 'TRANSFER',    1200, 'Internal transfer', 103, 107, NULL, NULL, 2);
INSERT INTO Transaction VALUES (524, DATE '2026-12-12', 'TRANSFER',    2000, 'Supplier payment to another bank', 110, NULL, 1, NULL, 5);
INSERT INTO Transaction VALUES (525, DATE '2026-12-05', 'TRANSFER',     500, 'Transfer to another bank', 106, NULL, 2, NULL, NULL);
INSERT INTO Transaction VALUES (526, DATE '2026-11-21', 'WITHDRAWAL',   100, 'ATM withdrawal', 103, NULL, NULL, 203, NULL);
INSERT INTO Transaction VALUES (527, DATE '2026-11-30', 'TRANSFER',     350, 'Internal transfer', 107, 108, NULL, NULL, NULL);
INSERT INTO Transaction VALUES (528, DATE '2026-12-03', 'DEPOSIT',      600, 'Cash deposit', 109, NULL, NULL, NULL, 2);
INSERT INTO Transaction VALUES (529, DATE '2026-08-20', 'WITHDRAWAL',    75, 'ATM withdrawal before the card was blocked', 107, NULL, NULL, 208, NULL);

COMMIT;

SET ECHO OFF


/* =====================================================================
   3. CHECK THAT THE DATA LOADED CORRECTLY                   [homeworku]

   TEST        1. Row counts.
               2. The special cases needed by Part 2 are present.
               3. Each balance matches its history.
               4. Rules that constraints cannot enforce.
   EXPECT      1. Branch 4, Employee 5, Customer 8, Account 10,
                  Customer_Account 14, Card 8, Loan 8, Loan_Payment 14,
                  External_Customer 3, Transaction 29.
               2. Every count is above 0.
               3. DIFFERENCE is 0 for all 10 accounts.
               4. PROBLEMS is 0 on every line.
   SCREENSHOT  All four.

   Checks 1 to 4 describe the data just after loading. Later tests in
   Part 2 change the data, so check 3 may then show differences.

   INTERVIEW
   I counted the rows, then recalculated each balance from its deposits,
   withdrawals, transfers and loan payments. I also checked rules that a
   constraint cannot express, such as shares of an account adding up to 1.
   ===================================================================== */
PROMPT
PROMPT ===== CHECK 1: ROW COUNTS =====
SET ECHO ON

          SELECT 'Branch' AS table_name, COUNT(*) AS row_count FROM Branch
UNION ALL SELECT 'Employee',          COUNT(*) FROM Employee
UNION ALL SELECT 'Customer',          COUNT(*) FROM Customer
UNION ALL SELECT 'Account',           COUNT(*) FROM Account
UNION ALL SELECT 'Customer_Account',  COUNT(*) FROM Customer_Account
UNION ALL SELECT 'Card',              COUNT(*) FROM Card
UNION ALL SELECT 'Loan',              COUNT(*) FROM Loan
UNION ALL SELECT 'Loan_Payment',      COUNT(*) FROM Loan_Payment
UNION ALL SELECT 'External_Customer', COUNT(*) FROM External_Customer
UNION ALL SELECT 'Transaction',       COUNT(*) FROM Transaction;

SET ECHO OFF
PROMPT
PROMPT ===== CHECK 2: SPECIAL CASES FOR PART 2 =====
SET ECHO ON

COLUMN test_case FORMAT A45
SELECT 'Accounts 101 and 102' AS test_case, COUNT(*) AS found
FROM   Account WHERE Account_ID IN (101, 102)
UNION ALL
SELECT 'Shared accounts', COUNT(*)
FROM   (SELECT Account_ID FROM Customer_Account
        GROUP BY Account_ID HAVING COUNT(*) > 1)
UNION ALL
SELECT 'Valid cards', COUNT(*) FROM Card
WHERE  Card_Status = 'ACTIVE' AND Expiration_Date >= TRUNC(SYSDATE)
UNION ALL
SELECT 'Blocked cards', COUNT(*) FROM Card WHERE Card_Status = 'BLOCKED'
UNION ALL
SELECT 'Cards past their expiration date', COUNT(*) FROM Card
WHERE  Expiration_Date < TRUNC(SYSDATE)
UNION ALL
SELECT 'Approved loans not fully paid', COUNT(*) FROM Loan l
WHERE  l.Approval_Status = 'APPROVED'
AND    l.Loan_Amount > (SELECT NVL(SUM(p.Payment_Amount), 0)
                        FROM Loan_Payment p WHERE p.Loan_ID = l.Loan_ID)
UNION ALL
SELECT 'Late payments with a fee', COUNT(*) FROM Loan_Payment
WHERE  Payment_Status = 'LATE' AND Late_Fee > 0
UNION ALL
SELECT 'Deposits above 10,000', COUNT(*) FROM Transaction
WHERE  Transaction_Type = 'DEPOSIT' AND Amount > 10000;

SET ECHO OFF
PROMPT
PROMPT ===== CHECK 3: BALANCES MATCH THE HISTORY =====
SET ECHO ON

SELECT a.Account_ID, a.Balance, h.calculated,
       a.Balance - h.calculated AS difference
FROM   Account a
JOIN  (SELECT account_id, SUM(amount) AS calculated
       FROM  (SELECT Sender_Account_ID AS account_id,
                     DECODE(Transaction_Type, 'DEPOSIT', Amount, -Amount) AS amount
              FROM   Transaction
              UNION ALL
              SELECT Receiver_Account_ID, Amount
              FROM   Transaction WHERE Receiver_Account_ID IS NOT NULL
              UNION ALL
              SELECT Account_ID, -Payment_Amount FROM Loan_Payment)
       GROUP BY account_id) h ON h.account_id = a.Account_ID
ORDER  BY a.Account_ID;

SET ECHO OFF
PROMPT
PROMPT ===== CHECK 4: RULES THAT CONSTRAINTS CANNOT ENFORCE =====
SET ECHO ON

COLUMN rule FORMAT A50
SELECT 'Customers without an account' AS rule, COUNT(*) AS problems
FROM   Customer c
WHERE  NOT EXISTS (SELECT 1 FROM Customer_Account ca
                   WHERE ca.Customer_ID = c.Customer_ID)
UNION ALL
SELECT 'Accounts whose shares do not add up to 1', COUNT(*)
FROM   (SELECT a.Account_ID
        FROM   Account a
        LEFT   JOIN Customer_Account ca ON ca.Account_ID = a.Account_ID
        GROUP  BY a.Account_ID
        HAVING NVL(SUM(ca.Ownership_Share), 0) <> 1)
UNION ALL
SELECT 'Cards whose customer does not own the account', COUNT(*)
FROM   Card k
WHERE  NOT EXISTS (SELECT 1 FROM Customer_Account ca
                   WHERE ca.Customer_ID = k.Customer_ID
                   AND   ca.Account_ID  = k.Account_ID)
UNION ALL
SELECT 'Card transactions on a different account', COUNT(*)
FROM   Transaction t JOIN Card k ON k.Card_ID = t.Card_ID
WHERE  k.Account_ID <> t.Sender_Account_ID
UNION ALL
SELECT 'Card transactions outside the card dates', COUNT(*)
FROM   Transaction t JOIN Card k ON k.Card_ID = t.Card_ID
WHERE  t.Transaction_Date NOT BETWEEN k.Issue_Date AND k.Expiration_Date
UNION ALL
SELECT 'Payments by someone other than the borrower', COUNT(*)
FROM   Loan_Payment p JOIN Loan l ON l.Loan_ID = p.Loan_ID
WHERE  p.Customer_ID <> l.Customer_ID
UNION ALL
SELECT 'Payments from an account the customer lacks', COUNT(*)
FROM   Loan_Payment p
WHERE  NOT EXISTS (SELECT 1 FROM Customer_Account ca
                   WHERE ca.Customer_ID = p.Customer_ID
                   AND   ca.Account_ID  = p.Account_ID)
UNION ALL
SELECT 'Payments on loans that are not approved', COUNT(*)
FROM   Loan_Payment p JOIN Loan l ON l.Loan_ID = p.Loan_ID
WHERE  l.Approval_Status <> 'APPROVED'
UNION ALL
SELECT 'Payments with a wrong remaining balance', COUNT(*)
FROM   (SELECT p.Remaining_Balance,
               l.Loan_Amount - SUM(p.Payment_Amount) OVER
                 (PARTITION BY p.Loan_ID ORDER BY p.Payment_Date, p.Payment_ID)
                 AS calculated
        FROM   Loan_Payment p JOIN Loan l ON l.Loan_ID = p.Loan_ID)
WHERE  Remaining_Balance <> calculated
UNION ALL
SELECT 'Payments whose status or fee does not match dates', COUNT(*)
FROM   Loan_Payment
WHERE  (Payment_Date >  Account_Cut_Off_Date
        AND (Payment_Status <> 'LATE' OR NVL(Late_Fee, 0) = 0))
OR     (Payment_Date <= Account_Cut_Off_Date
        AND (Payment_Status <> 'PAID' OR NVL(Late_Fee, 0) > 0));

SET ECHO OFF


/* =====================================================================
   4. CHECK THAT THE CONSTRAINTS WORK                        [homeworku]

   TEST        Six rows that break a rule. Each must be refused.
   EXPECT      A. ORA-00001, duplicate card number   (UQ_CARD_NUMBER)
               B. ORA-02291, branch 99 does not exist (FK_ACCOUNT_BRANCH)
               C. ORA-02290, unknown type             (CK_TRANS_TYPE or
                  CK_TRANS_TARGET, because the row breaks both)
               D. ORA-02290, negative balance         (CK_ACCOUNT_BALANCE)
               E. ORA-02292, branch 1 still has rows that point to it
               F. ORA-01400, a loan without a customer
               These errors are deliberate, and no data changes.
   SCREENSHOT  All six errors.
   ===================================================================== */
WHENEVER SQLERROR CONTINUE
PROMPT
PROMPT ===== CONSTRAINT TESTS: SIX DELIBERATE ERRORS =====
SET ECHO ON

/* A. EXPECT ORA-00001 */
INSERT INTO Card VALUES (299, '4000000000000201', 'DEBIT', DATE '2030-01-01', '999', DATE '2026-01-01', 'ACTIVE', 101, 1);

/* B. EXPECT ORA-02291 */
INSERT INTO Account VALUES (199, 'ACC-000199', 'CHECKING', 0, DATE '2026-12-01', 99);

/* C. EXPECT ORA-02290 */
INSERT INTO Transaction VALUES (599, DATE '2026-12-01', 'REFUND', 10, NULL, 101, NULL, NULL, NULL, NULL);

/* D. EXPECT ORA-02290 */
UPDATE Account SET Balance = -1 WHERE Account_ID = 101;

/* E. EXPECT ORA-02292 */
DELETE FROM Branch WHERE Branch_ID = 1;

/* F. EXPECT ORA-01400 */
INSERT INTO Loan VALUES (399, 1000, 5, 12, DATE '2026-12-01', 'PENDING', NULL);

ROLLBACK;

SET ECHO OFF
SPOOL OFF
SET DEFINE ON
PROMPT
PROMPT Finished. The real output is in part1_schema_output.txt.
PROMPT Now type EXIT and run the Q9 backup from cmd (section 5 of the script).


/* =====================================================================
   5. Q9: BACK UP ALL OBJECTS OF homeworku            [cmd, not SQL*Plus]

   Type these in cmd, after EXIT. exp is a Windows program, not SQL.

     cd C:\Users\d1Ab\Downloads
     set NLS_LANG=AMERICAN_AMERICA.AL32UTF8
     exp homeworku FILE=homeworku_backup.dmp LOG=homeworku_backup.log OWNER=homeworku STATISTICS=NONE

   exp asks for the password, so it never appears in the command.

     FILE        the backup itself
     LOG         the log the question asks us to attach
     OWNER       exports everything that belongs to homeworku
     STATISTICS  NONE leaves out optimizer statistics, which avoids the
                 warning EXP-00091
     NLS_LANG    matches the database character set, so no conversion

   TEST        Read the log, then list what is inside the dump. SHOW=Y only
               displays the contents. It does not import anything.

     type homeworku_backup.log
     imp homeworku FILE=homeworku_backup.dmp FULL=Y SHOW=Y LOG=homeworku_backup_contents.log

   EXPECT      The 10 tables, with the row counts of check 1, and
               "Export terminated successfully without warnings."
               The second command ends with
               "Import terminated successfully without warnings."
   SCREENSHOT  The exp command with its full output.
   ATTACH      homeworku_backup.log

   RUN IT AGAIN AFTER PART 2
   The question asks for ALL objects. Views, triggers, functions and the
   audit table do not exist yet, so take the final backup, and its log,
   when Part 2 is finished. The same command overwrites both files.

   INTERVIEW
   exp with OWNER is a logical backup of one schema: it saves the table
   definitions, rows, indexes, constraints and code in one dump file.
   imp restores it. It does not replace a physical backup of the datafiles.


   RESET. Only to build the tables again from zero.
   WARNING: this deletes all data in the 10 tables, and their triggers.
   Run as homeworku. Remove the leading "--".

   --  DROP TABLE Transaction       CASCADE CONSTRAINTS PURGE;
   --  DROP TABLE External_Customer CASCADE CONSTRAINTS PURGE;
   --  DROP TABLE Loan_Payment      CASCADE CONSTRAINTS PURGE;
   --  DROP TABLE Loan              CASCADE CONSTRAINTS PURGE;
   --  DROP TABLE Card              CASCADE CONSTRAINTS PURGE;
   --  DROP TABLE Customer_Account  CASCADE CONSTRAINTS PURGE;
   --  DROP TABLE Account           CASCADE CONSTRAINTS PURGE;
   --  DROP TABLE Customer          CASCADE CONSTRAINTS PURGE;
   --  DROP TABLE Employee          CASCADE CONSTRAINTS PURGE;
   --  DROP TABLE Branch            CASCADE CONSTRAINTS PURGE;
   ===================================================================== */
