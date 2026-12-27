/* =====================================================================
   DB2 PROJECT 2026-2027 - LIVE DEMO, PART 1 (Q1 TO Q8)
   Only SELECT statements. It changes nothing and does not restart the
   database. Run it as SYSDBA. In cmd:
     cd C:\Users\d1Ab\Downloads
     sqlplus / as sysdba
     @demo_part1_sysdba.sql
   ===================================================================== */
SET LINESIZE 160
SET PAGESIZE 100
COLUMN file_name            FORMAT A60
COLUMN tablespace_name      FORMAT A15
COLUMN name                 FORMAT A60
COLUMN component            FORMAT A30
COLUMN property_name        FORMAT A25
COLUMN property_value       FORMAT A20
COLUMN username             FORMAT A12
COLUMN account_status       FORMAT A16
COLUMN default_tablespace   FORMAT A15
COLUMN temporary_tablespace FORMAT A15
COLUMN profile              FORMAT A12
COLUMN resource_name        FORMAT A25
COLUMN limit                FORMAT A12
COLUMN grantee              FORMAT A14
COLUMN owner                FORMAT A8
COLUMN table_name           FORMAT A12
COLUMN privilege            FORMAT A20

PROMPT ===== Q1. Tablespace homeworkts: 3 files, 1000 MB at first =====
SELECT file_name, bytes/1048576 AS size_mb, autoextensible, maxbytes/1048576 AS max_mb
FROM   dba_data_files WHERE tablespace_name = 'HOMEWORKTS' ORDER BY file_name;

PROMPT ===== Q2. Control files, and the database is open =====
SELECT name FROM v$controlfile;
SELECT open_mode FROM v$database;

PROMPT ===== Q3. Current size of the memory components =====
SELECT component, current_size/1048576 AS size_mb
FROM   v$memory_dynamic_components WHERE current_size > 0 ORDER BY current_size DESC;

PROMPT ===== Q4. Default temporary tablespace =====
SELECT property_name, property_value FROM database_properties
WHERE  property_name = 'DEFAULT_TEMP_TABLESPACE';
SELECT file_name, bytes/1048576 AS size_mb FROM dba_temp_files
WHERE  tablespace_name = 'HOMEWORKTEMP';

PROMPT ===== Q5. Profile homeworkpf =====
SELECT resource_name, limit FROM dba_profiles
WHERE  profile = 'HOMEWORKPF' AND limit <> 'DEFAULT' ORDER BY resource_name;

PROMPT ===== Q6. User homeworku =====
SELECT username, account_status, default_tablespace, temporary_tablespace, profile
FROM   dba_users WHERE username = 'HOMEWORKU';
SELECT tablespace_name, max_bytes/1048576 AS quota_mb
FROM   dba_ts_quotas WHERE username = 'HOMEWORKU';

PROMPT ===== Q7. Role homeworkrole =====
SELECT grantee, privilege FROM dba_sys_privs WHERE grantee = 'HOMEWORKROLE';
SELECT grantee, owner, table_name, privilege FROM dba_tab_privs WHERE grantee = 'HOMEWORKROLE';
SELECT grantee, granted_role FROM dba_role_privs WHERE grantee = 'HOMEWORKU';

PROMPT ===== Q8. Redo log groups. The switch itself: ALTER SYSTEM SWITCH LOGFILE; =====
SELECT group#, sequence#, status FROM v$log ORDER BY group#;
