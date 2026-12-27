# Bank Management System (DB2 Project 2026-2027)

Practical assignment for Databases 2 at Damascus University, Faculty of Informatics Engineering,
Department of Software Engineering and Information Systems.

It covers Oracle administration, a bank schema, PL/SQL, triggers, an audit log, indexes and a deadlock.
Written for Oracle 11g XE 11.2.0.2 on Windows and run in SQL*Plus.

## Contents

| Script | Covers | Real output |
|---|---|---|
| [part1_admin_q1_q8.sql](scripts/part1_admin_q1_q8.sql) | Part 1, Q1 to Q8: administration | [part1_output.txt](outputs/part1_output.txt) |
| [part1_schema_q9_q10.sql](scripts/part1_schema_q9_q10.sql) | Part 1, Q10 and Q9: schema, test data, backup | [part1_schema_output.txt](outputs/part1_schema_output.txt), [homeworku_backup.log](outputs/homeworku_backup.log) |
| [part2_plsql_q1_q5.sql](scripts/part2_plsql_q1_q5.sql) | Part 2, Q1 to Q5: PL/SQL and triggers | [part2_plsql_output.txt](outputs/part2_plsql_output.txt) |
| [part2_audit_q6_q8.sql](scripts/part2_audit_q6_q8.sql) | Part 2, Q6 to Q8: audit log, bitmap indexes | [part2_q6_q8_output.txt](outputs/part2_q6_q8_output.txt) |
| [part2_indexes_q9_q10.sql](scripts/part2_indexes_q9_q10.sql) | Part 2, Q9 and Q10: indexes, explain plan | [part2_q9_q10_output.txt](outputs/part2_q9_q10_output.txt) |
| [part2_deadlock_q11.sql](scripts/part2_deadlock_q11.sql) | Part 2, Q11: deadlock | [part2_q11_output.txt](outputs/part2_q11_output.txt), [alert log and trace](outputs/part2_q11_alert_and_trace.txt) |

The full report, in Arabic, is [report/DB2_Report.pdf](report/DB2_Report.pdf).

## Live demo

These scripts show the finished work. Run them after all the scripts above.

| Script | Shows | Run as |
|---|---|---|
| [demo_part1_sysdba.sql](scripts/demo_part1_sysdba.sql) | Part 1, Q1 to Q8, with SELECT statements only | SYSDBA, in SQL*Plus |
| [demo_part1_q7.sql](scripts/demo_part1_q7.sql) | Part 1, Q7: what the role allows, with 1 deliberate error | homeworku, in SQL Developer with F5 |
| [demo_part1_q8.sql](scripts/demo_part1_q8.sql) | Part 1, Q8: a forced redo log switch | SYSTEM, in SQL Developer with F5 |
| [demo_part2_homeworku.sql](scripts/demo_part2_homeworku.sql) | Part 2, Q1 to Q10, with 5 deliberate errors | homeworku, in SQL Developer with F5 |
| [demo_part2_q11.sql](scripts/demo_part2_q11.sql) | Part 2, Q11: a deadlock, step by step | homeworku in two windows, SYSTEM in a third. One line at a time with Ctrl+Enter, not F5 |

`demo_part2_homeworku.sql` ends with the same balances it started with. Each run adds 2 transactions and 4 audit log rows.

## Running it

Run the scripts in the order of the first table. Each one starts with its own instructions.
Where they say `cd C:\Users\d1Ab\Downloads`, use the folder that holds the scripts instead.

- `part1_admin_q1_q8.sql` restarts the database and should be run only once.
- `part2_deadlock_q11.sql` is a list of steps for three windows. Do not run it as one file.

## Passwords

No password is stored here. It is typed in when it is needed.
Database dumps and password files are excluded by `.gitignore`.
