-- PART 1, Q8: force a redo log switch. Connection: XE_SYSTEM. Press F5.
-- EXPECT the word CURRENT to move to the other group
SELECT group#, sequence#, status FROM v$log;
ALTER SYSTEM SWITCH LOGFILE;
SELECT group#, sequence#, status FROM v$log;
