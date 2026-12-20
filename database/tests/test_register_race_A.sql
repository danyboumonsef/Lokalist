-- test_register_race_A.sql   (window A)
-- CONCURRENCY TEST 4: two people create an account with the same email at the same time. Exactly one must
-- get it, and the other must get the readable "already exists" message (not a raw duplicate-key error).
--
-- How to run:
--   1. Open this file in one SSMS window and test_register_race_B.sql in a second window.
--   2. Run window A. It creates the account and keeps its transaction open for 10 seconds.
--   3. Within those 10 seconds, run window B.
--
-- What you see: B does not answer straight away. The email does not exist yet, so there is no row to lock;
-- A's check WITH (UPDLOCK, HOLDLOCK) locked the empty place in UQ_Users_Email where that email goes
-- (a key-range lock). B's check needs the same place and waits. When A commits, B continues, finds the
-- email taken, and is refused with 50313.
--
-- Can be run again: the setup removes the account an earlier run created. (Deleting is fine here: it is a
-- test account with no reservations or reviews.)

USE EventDiscovery;
GO
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

DELETE FROM dbo.Users WHERE Email = N'race@example.com';

PRINT 'A: creating race@example.com and holding the transaction for 10 seconds. Run window B now.';

BEGIN TRAN;
    -- sp_RegisterUser has its own BEGIN TRAN and COMMIT inside. Because this outer transaction is open,
    -- its COMMIT only counts down; the locks are kept until the COMMIT below.
    EXEC dbo.sp_RegisterUser @Username = N'race_a', @Email = N'race@example.com', @Password = N'RaceTest2026';

    WAITFOR DELAY '00:00:10';
COMMIT;

PRINT 'A: committed.';

SELECT UserID, Username, Email FROM dbo.Users WHERE Email = N'race@example.com';
GO
