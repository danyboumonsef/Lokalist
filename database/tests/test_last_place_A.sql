-- test_last_place_A.sql   (window A)
-- CONCURRENCY TEST 1: two users reserve the last place at the same time. Exactly one must get it.
--
-- How to run:
--   1. Open this file in one SSMS window and test_last_place_B.sql in a second window.
--   2. Run window A. It reserves the last place and keeps its transaction open for 10 seconds.
--   3. Within those 10 seconds, run window B.
--
-- What you see: B does not answer straight away. It waits, because A holds the UPDLOCK on the event row.
-- When A commits, B continues, reads ReservedCount = Capacity, and is refused with "The event is full."
--
-- Can be run again: the setup below puts the event back to "one place left" each time.

USE EventDiscovery;
GO
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

DECLARE @EventID INT = 8;       -- venue 1, tomorrow
DECLARE @UserA   INT = 5000;
DECLARE @UserB   INT = 5001;
DECLARE @ActiveCount INT;

-- Setup: cancel what an earlier run of this test left behind, then leave exactly one place.
UPDATE dbo.Reservations
SET Status = 'Cancelled', CancelledAt = SYSDATETIME()
WHERE EventID = @EventID
  AND UserID IN (@UserA, @UserB)
  AND Status = 'Active';

SELECT @ActiveCount = COUNT(*)
FROM dbo.Reservations
WHERE EventID = @EventID AND Status = 'Active';

UPDATE dbo.Events
SET ReservedCount = @ActiveCount,
    Capacity      = @ActiveCount + 1
WHERE EventID = @EventID;

SELECT 'Before' AS Moment, Capacity, ReservedCount, Capacity - ReservedCount AS PlacesLeft
FROM dbo.Events
WHERE EventID = @EventID;

PRINT 'A: reserving the last place and holding the transaction for 10 seconds. Run window B now.';

BEGIN TRAN;
    -- sp_ReserveSpot has its own BEGIN TRAN and COMMIT inside. Because this outer transaction is open,
    -- its COMMIT only counts down; the locks are kept until the COMMIT below.
    EXEC dbo.sp_ReserveSpot @UserID = @UserA, @EventID = @EventID;

    WAITFOR DELAY '00:00:10';
COMMIT;

PRINT 'A: committed.';

SELECT 'After' AS Moment, Capacity, ReservedCount, Capacity - ReservedCount AS PlacesLeft
FROM dbo.Events
WHERE EventID = @EventID;
GO
