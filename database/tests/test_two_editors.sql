-- test_two_editors.sql
-- CONCURRENCY TEST 3: two owners (or two browser tabs) edit the same event. The second save must not
-- silently overwrite the first.
--
-- Runs in one window. Both "editors" read the event at the start and so hold the same RowVer.
-- Editor 1 saves: accepted, and SQL Server gives the row a new RowVer.
-- Editor 2 saves with the RowVer it read earlier: no row matches, error 50306, asked to reload.
--
-- Leaves the event as it was: the last step puts the original title back.

USE EventDiscovery;
GO
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

DECLARE @EventID INT = 8;       -- venue 1, tomorrow
DECLARE @OwnerID INT = 2;       -- owner of venue 1

DECLARE @CategoryID    INT;
DECLARE @OriginalTitle NVARCHAR(150);
DECLARE @Description   NVARCHAR(1000);
DECLARE @StartTime     DATETIME2(0);
DECLARE @EndTime       DATETIME2(0);
DECLARE @Capacity      INT;
DECLARE @RowVerRead    BINARY(8);
DECLARE @RowVerNow     BINARY(8);

-- Both editors open the edit form: same data, same RowVer.
SELECT @CategoryID    = CategoryID,
       @OriginalTitle = Title,
       @Description   = Description,
       @StartTime     = StartTime,
       @EndTime       = EndTime,
       @Capacity      = Capacity,
       @RowVerRead    = RowVer
FROM dbo.Events
WHERE EventID = @EventID;

PRINT CONCAT('Both editors read RowVer ', CONVERT(VARCHAR(18), @RowVerRead, 1));

-- Editor 1 saves.
EXEC dbo.sp_UpdateEvent
     @OwnerID = @OwnerID, @EventID = @EventID, @CategoryID = @CategoryID,
     @Title = N'Changed by editor 1', @Description = @Description,
     @StartTime = @StartTime, @EndTime = @EndTime, @Capacity = @Capacity,
     @RowVer = @RowVerRead;

SELECT @RowVerNow = RowVer FROM dbo.Events WHERE EventID = @EventID;
PRINT CONCAT('Editor 1 saved. RowVer is now  ', CONVERT(VARCHAR(18), @RowVerNow, 1));

-- Editor 2 saves, still holding the old RowVer.
BEGIN TRY
    EXEC dbo.sp_UpdateEvent
         @OwnerID = @OwnerID, @EventID = @EventID, @CategoryID = @CategoryID,
         @Title = N'Changed by editor 2', @Description = @Description,
         @StartTime = @StartTime, @EndTime = @EndTime, @Capacity = @Capacity,
         @RowVer = @RowVerRead;
    PRINT 'FAIL  editor 2 overwrote editor 1';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50306, 'PASS  ', 'FAIL  '), 'editor 2 refused -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH

-- The title is editor 1's.
SELECT EventID, Title FROM dbo.Events WHERE EventID = @EventID;

-- Put the original title back, using the current RowVer (what a reload would give).
EXEC dbo.sp_UpdateEvent
     @OwnerID = @OwnerID, @EventID = @EventID, @CategoryID = @CategoryID,
     @Title = @OriginalTitle, @Description = @Description,
     @StartTime = @StartTime, @EndTime = @EndTime, @Capacity = @Capacity,
     @RowVer = @RowVerNow;

PRINT 'Original title restored.';
GO
