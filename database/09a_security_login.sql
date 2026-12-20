-- 09a_security_login.sql
-- Creates the SQL Server login EventApp, the account the API signs in with. Run it once per machine.
--
-- The password is not in this file. sqlcmd replaces $(EventAppPassword) with the value of the environment
-- variable of the same name. From PowerShell, in the repo folder:
--
--   $env:EventAppPassword = Read-Host "Password for EventApp"
--   sqlcmd -S "(local)" -E -C -b -i database\09a_security_login.sql
--
-- (In SSMS: turn on Query > SQLCMD Mode and add a line   :setvar EventAppPassword "..."   above, without
-- saving the file.)
--
-- Needs Mixed Mode authentication: server Properties > Security > "SQL Server and Windows Authentication mode",
-- then restart the SQL Server service. In Windows-only mode the login is created but cannot connect.
--
-- A login only lets the account reach the server. What it may do inside the database is in 09b.

USE master;
GO

IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'EventApp')
    CREATE LOGIN EventApp
        WITH PASSWORD = '$(EventAppPassword)',
             DEFAULT_DATABASE = EventDiscovery,
             CHECK_POLICY = ON;       -- the Windows password rules (length, complexity) apply to it
GO

PRINT '09a_security_login.sql: login EventApp is ready.';
GO
