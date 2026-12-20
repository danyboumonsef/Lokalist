-- performance_check.sql
-- Performance check for the key queries: page reads, plans and index sizes.
--
-- In SSMS, turn on "Include Actual Execution Plan" (Ctrl+M) before running, then look at:
--   * the Messages tab for "logical reads" (pages read; lower is better) and the times
--   * the Execution plan tab for each query: Index Seek, no Key Lookup, no Sort on Reservations
--
-- To get the "before" numbers: run a query inside a transaction that first drops its index, then roll back.
-- DDL is transactional in SQL Server, so the ROLLBACK puts the index back and nothing changes:
--     BEGIN TRAN;
--     DROP INDEX IX_Reservations_User_Status_CreatedAt ON dbo.Reservations;
--     SET STATISTICS IO ON;  EXEC dbo.sp_GetMyReservations @UserID = 102;  SET STATISTICS IO OFF;
--     ROLLBACK;
--
-- Measured on Nov 24, 2026, after re-seeding (logical reads, before -> after the indexes of 07):
--   sp_GetMyReservations   Reservations   1,620 -> 3    (scan of the whole table -> seek)
--   sp_GetEventAttendees   Reservations     444 -> 6    (key lookups + Sort -> seek, no lookup, no Sort)
--   sp_GetEventsToday      Events            75 -> 6    (scan of Events -> seeks only)
--   search for "trivia"    Events            76 -> 38   (LIKE reads every row -> full-text index; both find 200)

USE EventDiscovery;
GO
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

SET STATISTICS IO ON;
SET STATISTICS TIME ON;
GO

PRINT '=== 1. My reservations: UserID = @UserID AND Status = @Status ORDER BY CreatedAt DESC ===';
EXEC dbo.sp_GetMyReservations @UserID = 102;
GO

PRINT '=== 2. Event attendees: EventID = @EventID AND Status = ''Active'' ORDER BY CreatedAt ===';
EXEC dbo.sp_GetEventAttendees @OwnerID = 2, @EventID = 8;
GO

PRINT '=== 3. Today''s events in one area ===';
DECLARE @AreaID INT = (SELECT AreaID FROM dbo.Venues WHERE VenueID = 1);
EXEC dbo.sp_GetEventsToday @AreaID = @AreaID;
GO

PRINT '=== 4a. Search with LIKE ''%...%'': has to read every event ===';
SELECT COUNT(*) AS MatchesWithLike
FROM dbo.Events
WHERE Title LIKE N'%trivia%' OR Description LIKE N'%trivia%';
GO

PRINT '=== 4b. The same search with the full-text index ===';
SELECT COUNT(*) AS MatchesWithContains
FROM dbo.Events
WHERE CONTAINS((Title, Description), N'"trivia*"');
GO

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

-- Size of every index on the three tables the key queries use.
-- used_page_count is in 8 KB pages. Index id 1 is the table itself (the clustered index).
SELECT
    OBJECT_NAME(i.object_id)      AS TableName,
    i.name                        AS IndexName,
    i.type_desc                   AS IndexType,
    SUM(ps.row_count)             AS Rows,
    SUM(ps.used_page_count) * 8   AS SizeKB
FROM sys.indexes AS i
JOIN sys.dm_db_partition_stats AS ps ON ps.object_id = i.object_id
                                    AND ps.index_id  = i.index_id
WHERE i.object_id IN (OBJECT_ID('dbo.Reservations'), OBJECT_ID('dbo.Events'), OBJECT_ID('dbo.Venues'))
GROUP BY i.object_id, i.name, i.type_desc, i.index_id
ORDER BY TableName, i.index_id;
GO
