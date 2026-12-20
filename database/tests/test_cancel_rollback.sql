-- test_cancel_rollback.sql
-- ROLLBACK TEST: a failure in the middle of sp_CancelEvent must leave everything as it was.
--
-- sp_CancelEvent does: (2) cancel the event, (3) insert the notifications, (4) cancel the reservations.
-- This test makes step 4 fail, after steps 2 and 3 have already run, and shows that they were undone:
-- the "Before" and "After" rows below are identical.
--
-- How the failure is forced without touching the procedure: a temporary trigger on Reservations that
-- raises an error on any UPDATE. It is dropped again at the end.
-- If this script is ever stopped half way, run the DROP TRIGGER line by hand, or reservations cannot be
-- cancelled any more.

USE EventDiscovery;
GO
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

DROP TRIGGER IF EXISTS dbo.trg_Test_FailReservationUpdate;
DROP TABLE IF EXISTS #Snapshot;
GO

CREATE TABLE #Snapshot
(
    Moment             VARCHAR(10),
    EventStatus        VARCHAR(10),
    ReservedCount      INT,
    ActiveReservations INT,
    Notifications      INT
);

-- Before
INSERT INTO #Snapshot (Moment, EventStatus, ReservedCount, ActiveReservations, Notifications)
SELECT 'Before',
       e.Status,
       e.ReservedCount,
       (SELECT COUNT(*) FROM dbo.Reservations AS r WHERE r.EventID = e.EventID AND r.Status = 'Active'),
       (SELECT COUNT(*) FROM dbo.Notifications AS n
        JOIN dbo.Reservations AS r ON r.ReservationID = n.ReservationID
        WHERE r.EventID = e.EventID)
FROM dbo.Events AS e
WHERE e.EventID = 10;       -- venue 1, in three days
GO

CREATE TRIGGER dbo.trg_Test_FailReservationUpdate
ON dbo.Reservations
AFTER UPDATE
AS
    THROW 50999, 'Forced failure in step 4 (rollback test).', 1;
GO

-- The cancel: steps 2 and 3 succeed, step 4 hits the trigger.
BEGIN TRY
    EXEC dbo.sp_CancelEvent @OwnerID = 2, @EventID = 10;
    PRINT 'FAIL  sp_CancelEvent finished although step 4 should have failed';
END TRY
BEGIN CATCH
    PRINT CONCAT('sp_CancelEvent stopped with -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
GO

DROP TRIGGER IF EXISTS dbo.trg_Test_FailReservationUpdate;
GO

-- After
INSERT INTO #Snapshot (Moment, EventStatus, ReservedCount, ActiveReservations, Notifications)
SELECT 'After',
       e.Status,
       e.ReservedCount,
       (SELECT COUNT(*) FROM dbo.Reservations AS r WHERE r.EventID = e.EventID AND r.Status = 'Active'),
       (SELECT COUNT(*) FROM dbo.Notifications AS n
        JOIN dbo.Reservations AS r ON r.ReservationID = n.ReservationID
        WHERE r.EventID = e.EventID)
FROM dbo.Events AS e
WHERE e.EventID = 10;

SELECT * FROM #Snapshot;

-- One distinct row means Before and After are the same.
IF (SELECT COUNT(*)
    FROM (SELECT DISTINCT EventStatus, ReservedCount, ActiveReservations, Notifications FROM #Snapshot) AS d) = 1
    PRINT 'PASS  nothing changed: the event is still active, no reservation was cancelled, no notification was kept';
ELSE
    PRINT 'FAIL  something changed although the transaction should have been rolled back';

DROP TABLE #Snapshot;
GO
