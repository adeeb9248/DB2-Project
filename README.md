# DB2 Project 2026-2027

Oracle database project: administration, a bank schema, PL/SQL, triggers, indexes and a deadlock.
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

The full report is [report/DB2_Report.pdf](report/DB2_Report.pdf).

## Running it

Run the scripts in the order of the table. Each one starts with its own instructions.
Where they say `cd C:\Users\d1Ab\Downloads`, use the folder that holds the scripts instead.

- `part1_admin_q1_q8.sql` restarts the database and should be run only once.
- `part2_deadlock_q11.sql` is a list of steps for three windows. Do not run it as one file.

## Passwords

No password is stored here. The scripts ask for it when they run.
Database dumps and password files are excluded by `.gitignore`.
