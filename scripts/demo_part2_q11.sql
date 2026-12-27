-- PART 2, Q11: DEADLOCK. Do NOT press F5. Click a line, then Ctrl+Enter.

-- WINDOW A (connection homeworku)
UPDATE Account SET Balance = Balance - 500 WHERE Account_ID = 101;   -- step 1
UPDATE Account SET Balance = Balance + 500 WHERE Account_ID = 102;   -- step 3, it hangs
ROLLBACK;                                                            -- step 6
SELECT Account_ID, Balance FROM Account WHERE Account_ID IN (101, 102);

-- WINDOW B: press Ctrl+Shift+N here and paste these three lines there
UPDATE Account SET Balance = Balance - 300 WHERE Account_ID = 102;   -- step 2
UPDATE Account SET Balance = Balance + 300 WHERE Account_ID = 101;   -- step 5, now A shows ORA-00060
ROLLBACK;                                                            -- step 7

-- WINDOW C (connection XE_SYSTEM): who blocks whom. Paste it in an XE_SYSTEM tab, step 4
SELECT sid, username, blocking_session, event FROM v$session WHERE blocking_session IS NOT NULL;
