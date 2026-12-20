-- test_last_place_B.sql   (window B)
-- Run this within 10 seconds of starting test_last_place_A.sql. See that file for the explanation.

USE EventDiscovery;
GO
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

DECLARE @EventID INT = 8;
DECLARE @UserB   INT = 5001;
DECLARE @Started DATETIME2(3) = SYSDATETIME();

PRINT 'B: trying to reserve the same last place...';

BEGIN TRY
    EXEC dbo.sp_ReserveSpot @UserID = @UserB, @EventID = @EventID;
    PRINT 'B: reserved. This is only expected when window A was not running.';
END TRY
BEGIN CATCH
    PRINT CONCAT('B: refused -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH

PRINT CONCAT('B: waited ', DATEDIFF(SECOND, @Started, SYSDATETIME()), ' seconds for window A.');

-- The proof: the stored count, the real number of active rows, and the capacity all agree.
SELECT e.Capacity,
       e.ReservedCount,
       (SELECT COUNT(*) FROM dbo.Reservations AS r WHERE r.EventID = e.EventID AND r.Status = 'Active') AS ActiveRows
FROM dbo.Events AS e
WHERE e.EventID = @EventID;
GO
