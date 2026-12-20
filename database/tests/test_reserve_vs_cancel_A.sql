-- test_reserve_vs_cancel_A.sql   (window A: the owner)
-- CONCURRENCY TEST 2: a visitor reserves while the owner is cancelling the event.
--
-- How to run:
--   1. Open this file in one SSMS window and test_reserve_vs_cancel_B.sql in a second window.
--   2. Run window A. It cancels the event and keeps its transaction open for 10 seconds.
--   3. Within those 10 seconds, run window B.
--
-- What you see: B waits, because sp_CancelEvent and sp_ReserveSpot both begin by locking the event row.
-- When A commits, B continues, sees a cancelled event and is refused. No reservation can end up active on
-- a cancelled event, and no user can be left without a notification.
--
-- This test cancels event 9 for real. To run it again, change @EventID in both files to another future
-- event of venue 1 (7 is today's, 10 is in three days), or rebuild the data with run_all.sql.

USE EventDiscovery;
GO
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

DECLARE @EventID INT = 9;       -- venue 1, in two days
DECLARE @OwnerID INT = 2;       -- owner of venue 1

SELECT 'Before' AS Moment,
       e.Status,
       e.ReservedCount,
       (SELECT COUNT(*) FROM dbo.Reservations AS r WHERE r.EventID = e.EventID AND r.Status = 'Active') AS ActiveReservations,
       (SELECT COUNT(*) FROM dbo.Notifications AS n
        JOIN dbo.Reservations AS r ON r.ReservationID = n.ReservationID
        WHERE r.EventID = e.EventID) AS Notifications
FROM dbo.Events AS e
WHERE e.EventID = @EventID;

PRINT 'A: cancelling the event and holding the transaction for 10 seconds. Run window B now.';

BEGIN TRAN;
    EXEC dbo.sp_CancelEvent @OwnerID = @OwnerID, @EventID = @EventID;

    WAITFOR DELAY '00:00:10';
COMMIT;

PRINT 'A: committed.';

SELECT 'After' AS Moment,
       e.Status,
       e.ReservedCount,
       (SELECT COUNT(*) FROM dbo.Reservations AS r WHERE r.EventID = e.EventID AND r.Status = 'Active') AS ActiveReservations,
       (SELECT COUNT(*) FROM dbo.Notifications AS n
        JOIN dbo.Reservations AS r ON r.ReservationID = n.ReservationID
        WHERE r.EventID = e.EventID) AS Notifications
FROM dbo.Events AS e
WHERE e.EventID = @EventID;
GO
