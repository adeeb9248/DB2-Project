/* =====================================================================
   DB2 PROJECT 2026-2027 - PART 2: Q11 (DEADLOCK)
   Target: Oracle 11g XE 11.2.0.2 on Windows.

   DO NOT RUN THIS FILE WITH F5 OR @. It is a list of steps for three
   windows. Run one statement at a time with Ctrl+Enter.

   BEFORE  Run the other Part 2 scripts first.

   THE THREE WINDOWS (SQL Developer)
     1. Close SQL*Plus and any other homeworku window. homeworku may have
        only 2 sessions, and both are needed here.
     2. Open the homeworku connection. Its worksheet is SESSION 1.
     3. In that worksheet press Ctrl+Shift+N. This opens an UNSHARED
        worksheet, which is a separate session. It is SESSION 2.
        A normal new worksheet shares session 1, and nothing would block.
     4. Open a connection as SYSTEM. It is the DBA window.
     5. Tools > Preferences > Database > Advanced: Autocommit must be off.
        It is off by default.
     If SQL Developer cannot open session 2, use two cmd windows with
     "sqlplus homeworku" instead. The statements are the same.

   Nothing below changes the final balances: parts A and B end with
   ROLLBACK, and the test in part C ends by sending the money back.


   THE ANSWER IN SHORT

   What can happen   Both transfers debit first, so each one locks its own
                     sender: transfer 1 locks 101, transfer 2 locks 102.
                     Then each needs the row the other has locked. Neither
                     can continue: this is a DEADLOCK.

   The message       ORA-00060: deadlock detected while waiting for resource
                     Oracle finds it by itself within a few seconds. It
                     cancels ONE STATEMENT in one session, not the whole
                     transaction. That session keeps its earlier changes and
                     locks until it does ROLLBACK, so the other still waits.

   How to trace it   While they wait: V$SESSION (BLOCKING_SESSION), V$LOCK
                     and V$LOCKED_OBJECT. Afterwards: the alert log and the
                     trace file that Oracle writes for each ORA-00060.

   The right way     Every transfer locks both rows before changing anything,
                     always in the same order: lowest Account_ID first.
                     The second transfer then waits at the first row, holding
                     nothing, so a circle cannot form.
   ===================================================================== */


/* =====================================================================
   A. REPRODUCE THE DEADLOCK

   Order matters: 1, 2, 3, 4, then 5 within a minute or two.

   EXPECT      Step 3 hangs. After step 5, one window shows ORA-00060
               within a few seconds. Normally it is SESSION 1, which has
               waited longest. The other window keeps waiting.
   SCREENSHOT  Step 4 (the blocker), and the ORA-00060.

   INTERVIEW
   Each session holds one row and waits for the other's row.
   Oracle detects the circle and cancels one statement with ORA-00060.
   I then roll that session back, and the other one continues.
   ===================================================================== */

/* Step 0. SESSION 1. Write down both balances. */
SELECT Account_ID, Balance FROM Account WHERE Account_ID IN (101, 102);

/* Step 1. SESSION 1. Transfer 1 takes 500 from 101 and locks row 101. */
UPDATE Account SET Balance = Balance - 500 WHERE Account_ID = 101;

/* Step 2. SESSION 2. Transfer 2 takes 300 from 102 and locks row 102. */
UPDATE Account SET Balance = Balance - 300 WHERE Account_ID = 102;

/* Step 3. SESSION 1. Needs row 102. IT HANGS, which is correct. */
UPDATE Account SET Balance = Balance + 500 WHERE Account_ID = 102;

/* Step 4. DBA window. Run query B1 below now, while session 1 waits. */

/* Step 5. SESSION 2. Needs row 101. This closes the circle: ORA-00060. */
UPDATE Account SET Balance = Balance + 300 WHERE Account_ID = 101;

/* Step 6. The window that shows ORA-00060. This frees the other one. */
ROLLBACK;

/* Step 7. The other window. Its UPDATE has now finished. */
ROLLBACK;

/* Step 8. SESSION 1. EXPECT the balances of step 0. */
SELECT Account_ID, Balance FROM Account WHERE Account_ID IN (101, 102);


/* =====================================================================
   B. TRACE THE BLOCKING SESSIONS                              [SYSTEM]

   EXPECT      B1: one row. The waiting session, its event "enq: TX - row
                   lock contention", and the SID that blocks it.
               B2: both sessions, each with a lock on ACCOUNT, and on
                   AUDIT_LOG because the Q6 trigger writes there.
               B3: the folder of the alert log and the trace files.
               The two sessions have the same user, so tell them apart by
               SID. To see a window's own SID, run in it:
                 SELECT SYS_CONTEXT('USERENV', 'SID') FROM dual;
   SCREENSHOT  B1 while step 3 waits, and the alert log line.

   INTERVIEW
   BLOCKING_SESSION in V$SESSION shows who blocks whom. A deadlock lasts
   only seconds, so afterwards I read the trace file named in the alert
   log. It holds the deadlock graph and the SQL of both sessions.
   ===================================================================== */

/* B1. Who waits, for whom, and on which statement */
SELECT w.sid                AS waiting_sid,
       w.serial#            AS waiting_serial,
       w.username           AS waiting_user,
       w.event,
       w.seconds_in_wait,
       b.sid                AS blocking_sid,
       b.serial#            AS blocking_serial,
       b.username           AS blocking_user,
       b.status             AS blocking_status,
       o.object_name        AS locked_table,
       q.sql_text           AS waiting_sql
FROM   v$session w
JOIN   v$session b          ON b.sid       = w.blocking_session
LEFT   JOIN dba_objects o   ON o.object_id = w.row_wait_obj#
LEFT   JOIN v$sql q         ON q.sql_id       = w.sql_id
                           AND q.child_number = w.sql_child_number
WHERE  w.blocking_session IS NOT NULL;

/* B2. Every session that holds a lock on a homeworku table */
SELECT s.sid, s.serial#, s.username, s.program, o.object_name,
       DECODE(l.locked_mode, 2, 'Row share', 3, 'Row exclusive',
                             4, 'Share', 5, 'Share row exclusive',
                             6, 'Exclusive', l.locked_mode) AS lock_mode
FROM   v$locked_object l
JOIN   v$session s   ON s.sid       = l.session_id
JOIN   dba_objects o ON o.object_id = l.object_id
WHERE  o.owner = 'HOMEWORKU'
ORDER  BY s.sid, o.object_name;

/* B3. Where the alert log and the trace files are */
SELECT value AS trace_folder FROM v$diag_info WHERE name = 'Diag Trace';

/* Then in cmd, with that folder (the usual one on XE is shown):
     cd C:\oraclexe\app\oracle\diag\rdbms\xe\xe\trace
     findstr /C:"ORA-00060" alert_xe.log
   Each line names a .trc file. Open it and look for "Deadlock graph".

   If a session stays stuck, a DBA can end it. Take the numbers from B1.
     ALTER SYSTEM KILL SESSION 'blocking_sid,blocking_serial';             */


/* =====================================================================
   C. THE CORRECT TRANSFER                                  [SESSION 1]

   transfer_money from Q2 locks the sender first, as the question asks, so
   two opposite transfers can still deadlock. This version locks both
   accounts first, lowest Account_ID first, whatever the direction.

   It does not COMMIT. The caller decides, so debit, credit and the
   Transaction row are saved or undone together. On an error it undoes only
   its own work.

   TEST        The steps below. EXPECT is written beside each step.
   EXPECT      The second transfer waits, then finishes. No ORA-00060.
   SCREENSHOT  The procedure, session 2 waiting, and both finished.

   INTERVIEW
   Both transfers ask for account 101 first, whatever the direction. The
   second one waits there and holds nothing the first one needs.
   So there can be a short wait, but never a circle.
   ===================================================================== */

/* C1. SESSION 1. Run this block once with F5 after selecting it. */
BEGIN
  FOR s IN (SELECT 1 FROM dual
            WHERE NOT EXISTS (SELECT 1 FROM user_sequences
                              WHERE sequence_name = 'SEQ_SAFE_TRANSFER')) LOOP
    EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_safe_transfer START WITH 900001';
  END LOOP;
END;
/

CREATE OR REPLACE PROCEDURE transfer_money_safe (
  p_sender    IN Account.Account_ID%TYPE,
  p_receiver  IN Account.Account_ID%TYPE,
  p_amount    IN Account.Balance%TYPE
) IS
  v_first     Account.Account_ID%TYPE;
  v_second    Account.Account_ID%TYPE;
  v_balance   Account.Balance%TYPE;

  -- Locks one account row and checks that it exists
  PROCEDURE lock_account (p_id IN Account.Account_ID%TYPE) IS
    v_found  Account.Balance%TYPE;
  BEGIN
    SELECT Balance INTO v_found
    FROM   Account WHERE Account_ID = p_id FOR UPDATE;
    IF p_id = p_sender THEN
      v_balance := v_found;
    END IF;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20053, 'Account ' || p_id || ' does not exist');
  END;
BEGIN
  SAVEPOINT before_transfer;

  IF p_amount IS NULL OR p_amount <= 0 OR p_amount <> ROUND(p_amount, 2) THEN
    RAISE_APPLICATION_ERROR(-20051, 'The amount must be positive, with at most 2 decimals');
  END IF;
  IF p_sender IS NULL OR p_receiver IS NULL OR p_sender = p_receiver THEN
    RAISE_APPLICATION_ERROR(-20052, 'Sender and receiver must be two different accounts');
  END IF;

  -- Lock both rows, always the lowest Account_ID first.
  -- This fixed order is what prevents ORA-00060.
  v_first  := LEAST(p_sender, p_receiver);
  v_second := GREATEST(p_sender, p_receiver);
  lock_account(v_first);
  lock_account(v_second);

  IF v_balance < p_amount THEN
    RAISE_APPLICATION_ERROR(-20054, 'Not enough balance in account ' || p_sender);
  END IF;

  UPDATE Account SET Balance = Balance - p_amount WHERE Account_ID = p_sender;
  UPDATE Account SET Balance = Balance + p_amount WHERE Account_ID = p_receiver;

  INSERT INTO Transaction (Transaction_ID, Transaction_Date, Transaction_Type,
                           Amount, Description, Sender_Account_ID, Receiver_Account_ID)
  VALUES (seq_safe_transfer.NEXTVAL, SYSDATE, 'TRANSFER',
          p_amount, 'Internal transfer (ordered locks)', p_sender, p_receiver);
EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK TO before_transfer;
    RAISE;
END;
/
SHOW ERRORS

/* C2. SESSION 1. EXPECT finishes at once. Do NOT commit yet. */
BEGIN transfer_money_safe(101, 102, 500); END;
/

/* C3. SESSION 2. EXPECT it hangs: it waits for row 101. No error comes,
       however long you wait. B1 in the DBA window shows the wait. */
BEGIN transfer_money_safe(102, 101, 300); END;
/

/* C4. SESSION 1. EXPECT session 2 finishes right after this. */
COMMIT;

/* C5. SESSION 2. */
COMMIT;

/* C6. SESSION 1. EXPECT 101 is 200 lower and 102 is 200 higher than in
       step 0, and two new TRANSFER rows, 500 and 300. */
SELECT Account_ID, Balance FROM Account WHERE Account_ID IN (101, 102);

SELECT Transaction_ID, Amount, Sender_Account_ID, Receiver_Account_ID
FROM   Transaction
WHERE  Transaction_ID >= 900001
ORDER  BY Transaction_ID;

/* C7. SESSION 1. The checks. EXPECT ORA-20054, ORA-20052, ORA-20053. */
BEGIN transfer_money_safe(101, 102, 99999999); END;
/
BEGIN transfer_money_safe(101, 101, 50); END;
/
BEGIN transfer_money_safe(101, 999, 50); END;
/

/* C8. SESSION 1. Send the difference back, so the balances are as in
       step 0. */
BEGIN transfer_money_safe(102, 101, 200); END;
/
COMMIT;
SELECT Account_ID, Balance FROM Account WHERE Account_ID IN (101, 102);
