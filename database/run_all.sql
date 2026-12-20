-- run_all.sql
-- Builds the whole database from nothing: database, tables, data, function, procedures, triggers, indexes
-- and full-text search. It takes under a minute.
--
-- WARNING: 02_tables.sql drops every table first, so all current data is replaced by a fresh seed.
-- Use it to move the data to "today" (the seed dates are counted from the day it runs).
--
-- Run it with sqlcmd from inside the database folder (":r" looks for the files in the current folder):
--
--     cd database
--     sqlcmd -S "(local)" -E -C -b -i run_all.sql
--
-- In SSMS, turn on Query > SQLCMD Mode first.
--
-- The security scripts are not included: 09a needs a password and is run once, and the permissions from
-- 09b survive a rebuild because the procedures are altered, not dropped. Run 09b after this script the first time.

:on error exit

:r 01_create_database.sql
:r 02_tables.sql
:r 03_seed.sql
:r 04_functions.sql
:r 05_procedures_read.sql
:r 05_procedures_write.sql
:r 06_triggers.sql
:r 07_indexes.sql
:r 08_fulltext.sql

PRINT 'run_all.sql: the database is ready.';
GO
