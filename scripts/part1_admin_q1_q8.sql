/* =====================================================================
   DB2 PROJECT 2026-2027 - PART 1: ORACLE ADMINISTRATION, Q1 TO Q8
   Target: Oracle 11g XE 11.2.0.2 on Windows. Run in SQL*Plus.

   HOW TO RUN
     1. Close SQL Developer. Q2 restarts the database.
     2. Open cmd and go to the folder that holds this file:
          cd C:\Users\d1Ab\Downloads
     3. sqlplus / as sysdba
     4. @part1_admin_q1_q8.sql
     5. Choose a password for homeworku when asked. Use letters and
        digits only. It is never displayed or written to the output file.
     The real output is saved in part1_output.txt, in the same folder.
     Run the file once. A second run repeats the restart, and every
     CREATE fails because the object already exists.
     To go one question at a time, paste the SETUP block first and answer
     the password prompt before you paste anything else.

   WHO RUNS WHAT
     Question         Connected as            Restarts the database
     Q1               SYSDBA                  no
     Q2               SYSDBA (required)       YES, the only restart
     Q3, Q4, Q5, Q6   SYSDBA                  no
     Q7               SYSDBA, then homeworku  no
     Q8               SYSDBA                  no
     Only Q2 strictly needs SYSDBA, because of SHUTDOWN and STARTUP.
     SYSTEM could run the administration steps of the others.

   READING THE OUTPUT
     Lines marked EXPECT say what should happen. They are not output.
     Only part1_output.txt and your screenshots are real output.
     Errors listed under EXPECT are deliberate: they prove a limit works.

   DECISIONS TO STATE IN THE REPORT
     Q1  2000 MB is the limit of each datafile, because MAXSIZE is a
         property of a datafile. The tablespace can reach 6000 MB.
         If the limit is meant for the whole tablespace, use
         MAXSIZE 667M, 667M and 666M instead.
     Q7  "homework" in the PDF is read as homeworku, the Q6 user.
     Q7  The other account's table is HR.REGIONS (sample account HR).

   Q9 (backup) and Q10 (schema) are in the next script.
   ===================================================================== */


/* ---------------------------------------------------------------- SETUP */
SET ECHO OFF
SET VERIFY OFF
SET LINESIZE 150
SET PAGESIZE 100
SET TRIMSPOOL ON
ACCEPT hw_pwd CHAR PROMPT 'Choose a password for homeworku: ' HIDE
CONNECT / AS SYSDBA
SPOOL part1_output.txt


/* =====================================================================
   Q1. TABLESPACE homeworkts                       [SYSDBA] [no restart]

   Three datafiles: 334 + 333 + 333 = 1000 MB.

   TEST        The query lists each file with its size, growth step, limit.
   EXPECT      3 rows, AUT = YES, NEXT_MB = 10, MAX_MB = 2000,
               and a total of 1000 MB.
   SCREENSHOT  CREATE TABLESPACE with "Tablespace created", and both queries.

   INTERVIEW
   A tablespace is logical storage, and its data sits in physical datafiles.
   Each file grows by 10 MB when it is full, and stops at 2000 MB.
   ===================================================================== */
PROMPT
PROMPT ===== Q1: TABLESPACE homeworkts =====
SET ECHO ON

CREATE TABLESPACE homeworkts
  DATAFILE
    'C:\oraclexe\app\oracle\oradata\XE\homeworkts01.dbf' SIZE 334M
      AUTOEXTEND ON NEXT 10M MAXSIZE 2000M,
    'C:\oraclexe\app\oracle\oradata\XE\homeworkts02.dbf' SIZE 333M
      AUTOEXTEND ON NEXT 10M MAXSIZE 2000M,
    'C:\oraclexe\app\oracle\oradata\XE\homeworkts03.dbf' SIZE 333M
      AUTOEXTEND ON NEXT 10M MAXSIZE 2000M;

COLUMN file_name FORMAT A55
SELECT d.file_name,
       d.bytes / 1024 / 1024                        AS size_mb,
       d.autoextensible                             AS aut,
       d.increment_by * t.block_size / 1024 / 1024  AS next_mb,
       d.maxbytes / 1024 / 1024                     AS max_mb
FROM   dba_data_files d
JOIN   dba_tablespaces t ON t.tablespace_name = d.tablespace_name
WHERE  d.tablespace_name = 'HOMEWORKTS'
ORDER  BY d.file_name;

SELECT tablespace_name, COUNT(*) AS files, SUM(bytes) / 1024 / 1024 AS total_mb
FROM   dba_data_files
WHERE  tablespace_name = 'HOMEWORKTS'
GROUP  BY tablespace_name;

SET ECHO OFF


/* =====================================================================
   Q2. CHECK THE CONTROL FILES BEFORE OPENING THE DATABASE

   *** SYSDBA REQUIRED ***    *** RESTARTS THE DATABASE ***

   Startup stages:
     NOMOUNT  instance started, only the parameter file has been read
     MOUNT    control files read, users still cannot connect
     OPEN     datafiles and redo logs opened, users can connect
   So the check is done in MOUNT.

   TEST        The queries run while OPEN_MODE is still MOUNTED.
   EXPECT      OPEN_MODE = MOUNTED, then every control file listed with an
               empty STATUS. Empty means valid, INVALID means a problem.
               After ALTER DATABASE OPEN, OPEN_MODE = READ WRITE.
   SCREENSHOT  From STARTUP MOUNT to the final READ WRITE.

   INTERVIEW
   I start the database in MOUNT, where Oracle has read the control files
   but users cannot connect. I check V$CONTROLFILE, then open the database.
   ===================================================================== */
PROMPT
PROMPT ===== Q2: CONTROL FILES, CHECKED IN MOUNT (RESTART) =====
SET ECHO ON

SHUTDOWN IMMEDIATE
STARTUP MOUNT

SELECT name, open_mode, controlfile_type FROM v$database;

COLUMN name FORMAT A60
SELECT name, status, block_size, file_size_blks FROM v$controlfile;

SHOW PARAMETER control_files

SELECT type, records_total, records_used
FROM   v$controlfile_record_section
WHERE  type IN ('DATABASE', 'DATAFILE', 'REDO LOG', 'TABLESPACE');

ALTER DATABASE OPEN;

SELECT name, open_mode FROM v$database;

SET ECHO OFF


/* =====================================================================
   Q3. CURRENT SIZE OF EACH MEMORY COMPONENT       [SYSDBA] [no restart]

   TEST        Run the queries. CURRENT_SIZE is what is allocated now.
   EXPECT      Shared pool, buffer cache, large pool, java pool and others,
               in MB. The numbers depend on the machine.
               A component with 0 MB is not allocated, so it is filtered out.
   SCREENSHOT  Both queries with their rows.

   INTERVIEW
   V$MEMORY_DYNAMIC_COMPONENTS shows the current size of each component.
   The SGA is shared by all sessions, the PGA is private to each process.
   ===================================================================== */
PROMPT
PROMPT ===== Q3: MEMORY COMPONENTS =====
SET ECHO ON

COLUMN component FORMAT A30
SELECT component,
       current_size / 1024 / 1024 AS current_mb,
       min_size     / 1024 / 1024 AS min_mb,
       max_size     / 1024 / 1024 AS max_mb
FROM   v$memory_dynamic_components
WHERE  current_size > 0
ORDER  BY current_size DESC;

/* "PGA Target" above is a target. This is the PGA really allocated. */
SELECT name, ROUND(value / 1024 / 1024, 1) AS mb
FROM   v$pgastat
WHERE  name IN ('total PGA allocated', 'total PGA inuse');

SET ECHO OFF


/* =====================================================================
   Q4. DEFAULT TEMPORARY TABLESPACE, 200 MB        [SYSDBA] [no restart]

   The PDF gives no name, so it is called homeworktemp.

   TEST        Read the database default, and the file size.
   EXPECT      DEFAULT_TEMP_TABLESPACE = HOMEWORKTEMP, and one 200 MB file.
   SCREENSHOT  Both commands and both queries.

   INTERVIEW
   It holds temporary work such as large sorts and hash joins, not tables.
   As the database default, every user without another choice gets it.
   ===================================================================== */
PROMPT
PROMPT ===== Q4: DEFAULT TEMPORARY TABLESPACE =====
SET ECHO ON

CREATE TEMPORARY TABLESPACE homeworktemp
  TEMPFILE 'C:\oraclexe\app\oracle\oradata\XE\homeworktemp01.dbf' SIZE 200M;

ALTER DATABASE DEFAULT TEMPORARY TABLESPACE homeworktemp;

COLUMN property_name  FORMAT A30
COLUMN property_value FORMAT A20
SELECT property_name, property_value
FROM   database_properties
WHERE  property_name = 'DEFAULT_TEMP_TABLESPACE';

SELECT file_name, tablespace_name, bytes / 1024 / 1024 AS size_mb
FROM   dba_temp_files
WHERE  tablespace_name = 'HOMEWORKTEMP';

SET ECHO OFF


/* =====================================================================
   Q5. PROFILE homeworkpf                          [SYSDBA] [no restart]

   PASSWORD_LIFE_TIME and PASSWORD_LOCK_TIME are in days.
   IDLE_TIME is in minutes.
   PASSWORD_GRACE_TIME 0 makes the change compulsory on day 30. Without it,
   the DEFAULT profile normally allows 7 more days with only a warning.
   RESOURCE_LIMIT must be TRUE, or Oracle ignores IDLE_TIME and
   SESSIONS_PER_USER. The password limits work either way.

   TEST        The query here, then the tests after Q6, which need a user.
   EXPECT      RESOURCE_LIMIT = TRUE, and the limits 2, 15, 3, 30, 1, 0.
   SCREENSHOT  ALTER SYSTEM, CREATE PROFILE and the query.

   INTERVIEW
   A profile is a set of password and resource limits given to a user.
   Its session and idle limits only work when RESOURCE_LIMIT is TRUE.
   ===================================================================== */
PROMPT
PROMPT ===== Q5: PROFILE homeworkpf =====
SET ECHO ON

ALTER SYSTEM SET resource_limit = TRUE SCOPE = BOTH;
SHOW PARAMETER resource_limit

CREATE PROFILE homeworkpf LIMIT
  PASSWORD_LIFE_TIME     30
  PASSWORD_GRACE_TIME    0
  FAILED_LOGIN_ATTEMPTS  3
  PASSWORD_LOCK_TIME     1
  IDLE_TIME              15
  SESSIONS_PER_USER      2;

COLUMN limit FORMAT A15
SELECT resource_name, resource_type, limit
FROM   dba_profiles
WHERE  profile = 'HOMEWORKPF'
AND    limit <> 'DEFAULT'
ORDER  BY resource_type, resource_name;

SET ECHO OFF


/* =====================================================================
   Q6. USER homeworku                              [SYSDBA] [no restart]

   CREATE SESSION allows connecting. CREATE TABLE allows creating tables.
   Nothing else is granted, because the question says "only".

   TEST        Read the settings, then connect as homeworku: create a table
               (works), create a view (refused), exceed 100 MB (refused).
   EXPECT      HOMEWORKTS, HOMEWORKTEMP, HOMEWORKPF, and a 100 MB quota.
               EXPIRY_DATE is 30 days after today.
               SESSION_PRIVS lists only CREATE SESSION and CREATE TABLE.
               CREATE VIEW fails with ORA-01031, insufficient privileges.
               The 101 MB table fails with ORA-01536, quota exceeded.
   SCREENSHOT  CREATE USER and the grants, then the tests with both errors.

   INTERVIEW
   The user needs CREATE SESSION to connect and CREATE TABLE to build tables.
   The quota limits the space the user's objects can take in homeworkts.
   ===================================================================== */
PROMPT
PROMPT ===== Q6: USER homeworku =====
SET ECHO ON

CREATE USER homeworku IDENTIFIED BY "&hw_pwd"
  DEFAULT TABLESPACE homeworkts
  QUOTA 100M ON homeworkts
  PROFILE homeworkpf;

GRANT CREATE SESSION, CREATE TABLE TO homeworku;

COLUMN username             FORMAT A12
COLUMN default_tablespace   FORMAT A18
COLUMN temporary_tablespace FORMAT A20
COLUMN profile              FORMAT A12
SELECT username, default_tablespace, temporary_tablespace, profile,
       TO_CHAR(created, 'DD/MM/YYYY')     AS created,
       TO_CHAR(expiry_date, 'DD/MM/YYYY') AS expiry_date
FROM   dba_users
WHERE  username = 'HOMEWORKU';

SELECT tablespace_name, max_bytes / 1024 / 1024 AS quota_mb
FROM   dba_ts_quotas
WHERE  username = 'HOMEWORKU';

/* Q6 tests, as homeworku */
CONNECT homeworku/"&hw_pwd"
SHOW USER
SELECT privilege FROM session_privs;

CREATE TABLE q6_test (id NUMBER PRIMARY KEY);
SELECT table_name FROM user_tables;

/* EXPECT ORA-01031 */
CREATE VIEW q6_view AS SELECT id FROM q6_test;

/* EXPECT ORA-01536 */
CREATE TABLE q6_big (id NUMBER) SEGMENT CREATION IMMEDIATE
  STORAGE (INITIAL 101M);

DROP TABLE q6_test PURGE;

SET ECHO OFF


/* =====================================================================
   Q5 TEST: LOCK AFTER 3 FAILED LOGINS             [SYSDBA] [no restart]

   TEST        Three wrong passwords, then the correct one.
   EXPECT      ORA-01017 three times. Then ORA-28000, account is locked,
               even though the fourth password is correct.
               ACCOUNT_STATUS = LOCKED(TIMED), then OPEN after the unlock.
               "You are no longer connected" is normal here.
   SCREENSHOT  The four CONNECT attempts and the LOCKED(TIMED) row.
   ===================================================================== */
PROMPT
PROMPT ===== Q5 TEST: ACCOUNT LOCK =====
SET ECHO ON

CONNECT homeworku/wrong1
CONNECT homeworku/wrong2
CONNECT homeworku/wrong3
CONNECT homeworku/"&hw_pwd"

CONNECT / AS SYSDBA
COLUMN account_status FORMAT A16
SELECT username, account_status,
       TO_CHAR(lock_date, 'DD/MM/YYYY HH24:MI') AS lock_date
FROM   dba_users
WHERE  username = 'HOMEWORKU';

ALTER USER homeworku ACCOUNT UNLOCK;
SELECT username, account_status FROM dba_users WHERE username = 'HOMEWORKU';

SET ECHO OFF


/* =====================================================================
   Q7. ROLE homeworkrole                           [SYSDBA, then homeworku]
                                                   [no restart]

   Oracle has no CREATE INDEX system privilege. The INDEX privilege on a
   table cannot be granted to a role (ORA-01931). So the role gets
   CREATE ANY INDEX. An index on your own table needs neither one, so the
   test creates an index on HR's table.

   HR can stay locked. Its table can still be read and changed by others.

   TEST        A. Without the role, HR.REGIONS is not visible.
               B. After the grant, use each privilege once.
               C. Take away the direct CREATE SESSION from Q6. The login
                  still works, so CONNECT really comes from the role.
   EXPECT      A. ORA-00942, table or view does not exist.
               B. SELECT returns the rows. INSERT, UPDATE and DELETE each
                  affect 1 row and are rolled back. Index created.
                  HR.COUNTRIES fails with ORA-01031: it was not granted.
                  The error is not ORA-00942 as in A, because CREATE ANY INDEX
                  lets the user see that the table exists, but not read it.
               C. The CONNECT succeeds. The privilege is then given back.
   SCREENSHOT  The role and its grants, A, all of B, and C.

   INTERVIEW
   A role groups privileges, so I grant them to users in one step.
   I tested every privilege, and a table outside the role was refused.
   ===================================================================== */
PROMPT
PROMPT ===== Q7: ROLE homeworkrole =====
SET ECHO ON

/* A. Before the role. EXPECT ORA-00942 */
CONNECT homeworku/"&hw_pwd"
SELECT * FROM hr.regions;

/* Create the role */
CONNECT / AS SYSDBA
CREATE ROLE homeworkrole;
GRANT CREATE SESSION, CREATE ANY INDEX TO homeworkrole;
GRANT SELECT, INSERT, UPDATE, DELETE ON hr.regions TO homeworkrole;
GRANT homeworkrole TO homeworku;

/* C is prepared here: CONNECT can now only come from the role */
REVOKE CREATE SESSION FROM homeworku;

/* B and C. A role becomes active at the next login */
CONNECT homeworku/"&hw_pwd"
SHOW USER
SELECT role FROM session_roles;
SELECT role, privilege FROM role_sys_privs WHERE role = 'HOMEWORKROLE';

COLUMN owner      FORMAT A8
COLUMN table_name FORMAT A15
COLUMN privilege  FORMAT A20
SELECT role, owner, table_name, privilege
FROM   role_tab_privs
WHERE  role = 'HOMEWORKROLE';

/* Read */
SELECT * FROM hr.regions ORDER BY region_id;

/* DML, undone by the rollback */
INSERT INTO hr.regions (region_id, region_name) VALUES (99, 'Test region');
UPDATE hr.regions SET region_name = 'Changed' WHERE region_id = 99;
SELECT * FROM hr.regions WHERE region_id = 99;
DELETE FROM hr.regions WHERE region_id = 99;
ROLLBACK;

/* Create an index on another account's table */
CREATE INDEX q7_regions_ix ON hr.regions (region_name);
COLUMN index_name  FORMAT A15
COLUMN table_owner FORMAT A12
SELECT index_name, table_owner, table_name, status
FROM   user_indexes
WHERE  index_name = 'Q7_REGIONS_IX';
DROP INDEX q7_regions_ix;

/* A table that was not granted. EXPECT ORA-01031 */
SELECT * FROM hr.countries;

/* Give back the direct privilege from Q6 */
CONNECT / AS SYSDBA
GRANT CREATE SESSION TO homeworku;
COLUMN grantee FORMAT A12
SELECT grantee, granted_role FROM dba_role_privs WHERE grantee = 'HOMEWORKU';

SET ECHO OFF


/* =====================================================================
   Q8. FORCE A REDO LOG SWITCH                     [SYSDBA] [no restart]

   CURRENT   Oracle is writing to this group now.
   ACTIVE    Not current, but still needed for crash recovery.
   INACTIVE  No longer needed for crash recovery, so it can be reused.

   TEST        Compare the status before and after the switch.
   EXPECT      CURRENT moves to the other group, and its SEQUENCE# is one
               higher. The old group becomes ACTIVE or INACTIVE.
               After the checkpoint the old group is INACTIVE.
   SCREENSHOT  All three status queries and the switch between them.

   INTERVIEW
   ALTER SYSTEM SWITCH LOGFILE makes Oracle write to the next redo group.
   Redo logs record every change, so Oracle can recover after a crash.
   ===================================================================== */
PROMPT
PROMPT ===== Q8: REDO LOG SWITCH =====
SET ECHO ON

COLUMN member FORMAT A85
COLUMN status FORMAT A10
/* Before */
SELECT l.group#, l.sequence#, l.bytes / 1024 / 1024 AS mb, l.status, f.member
FROM   v$log l
JOIN   v$logfile f ON f.group# = l.group#
ORDER  BY l.group#;

ALTER SYSTEM SWITCH LOGFILE;

/* After the switch */
SELECT group#, sequence#, status, archived FROM v$log ORDER BY group#;

ALTER SYSTEM CHECKPOINT;

/* After the checkpoint */
SELECT group#, sequence#, status, archived FROM v$log ORDER BY group#;

SET ECHO OFF
SPOOL OFF
UNDEFINE hw_pwd
PROMPT
PROMPT Finished. The real output is in part1_output.txt.


/* =====================================================================
   MANUAL TESTS FOR Q5. They need more than one window.

   TEST 1: AT MOST 2 SESSIONS
     1. Close every homeworku connection, also in SQL Developer.
     2. In three cmd windows, run:  sqlplus homeworku
     EXPECT      Windows 1 and 2 connect. Window 3 gets ORA-02391,
                 exceeded simultaneous SESSIONS_PER_USER limit.
     SCREENSHOT  Window 3.

   TEST 2: DISCONNECT AFTER 15 IDLE MINUTES
     1. Connect as homeworku and run:  SELECT * FROM dual;
     2. Leave the window for 17 minutes, then run it again.
     EXPECT      ORA-02396, exceeded maximum idle time.
     SCREENSHOT  That error.
     While you wait, a SYSDBA window can show the status SNIPED:
       SELECT username, status, last_call_et FROM v$session
       WHERE username = 'HOMEWORKU';
     Oracle checks idle sessions periodically, so allow an extra minute
     or two.

   IN THE INTERVIEW
     SQL Developer connections as homeworku also count as sessions, and
     they are cut after 15 idle minutes. Reconnect just before your turn.


   UNDO EVERYTHING. Only to start again from zero.
   WARNING: DROP USER ... CASCADE also deletes the project's schema and data.
   Run as SYSDBA, with no homeworku session open. Remove the leading "--".

   --  DROP USER homeworku CASCADE;
   --  DROP ROLE homeworkrole;
   --  DROP PROFILE homeworkpf;
   --  ALTER DATABASE DEFAULT TEMPORARY TABLESPACE temp;
   --  DROP TABLESPACE homeworktemp INCLUDING CONTENTS AND DATAFILES;
   --  DROP TABLESPACE homeworkts INCLUDING CONTENTS AND DATAFILES;
   ===================================================================== */
