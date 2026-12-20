-- test_reserve_vs_cancel_B.sql   (window B: the visitor)
-- Run this within 10 seconds of starting test_reserve_vs_cancel_A.sql. See that file for the explanation.

USE EventDiscovery;
GO
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

DECLARE @EventID INT = 9;
DECLARE @UserID  INT = 5000;
DECLARE @Started DATETIME2(3) = SYSDATETIME();

PRINT 'B: trying to reserve a place on the event that is being cancelled...';

BEGIN TRY
    EXEC dbo.sp_ReserveSpot @UserID = @UserID, @EventID = @EventID;
    PRINT 'B: reserved. This is only expected when window A was not running.';
END TRY
BEGIN CATCH
    PRINT CONCAT('B: refused -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH

PRINT CONCAT('B: waited ', DATEDIFF(SECOND, @Started, SYSDATETIME()), ' seconds for window A.');

-- The proof: the event is cancelled and has no active reservation.
SELECT e.Status,
       e.ReservedCount,
       (SELECT COUNT(*) FROM dbo.Reservations AS r WHERE r.EventID = e.EventID AND r.Status = 'Active') AS ActiveRows
FROM dbo.Events AS e
WHERE e.EventID = @EventID;
GO
