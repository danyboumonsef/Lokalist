-- 08_fulltext.sql
-- Full-text search: the catalog, three full-text indexes, and sp_SearchEvents.
--
-- Why not LIKE '%word%'?  A normal index is sorted from the first letter, so it is useless when the pattern
-- starts with %: SQL Server has to read every row and scan every text. A full-text index is a list of words,
-- each with the rows that contain it, so finding a word is a lookup in that list.
--
-- Needs the Full-Text Search feature:  SELECT FULLTEXTSERVICEPROPERTY('IsFullTextInstalled')  must return 1.

USE EventDiscovery;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- A catalog is the container that holds full-text indexes.
IF NOT EXISTS (SELECT 1 FROM sys.fulltext_catalogs WHERE name = 'EventCatalog')
    CREATE FULLTEXT CATALOG EventCatalog;
GO

-- A table can have one full-text index. KEY INDEX names the unique index that identifies each row
-- (the primary key). CHANGE_TRACKING AUTO keeps the word list up to date when rows change.
-- LANGUAGE 1033 is English: it decides how text is split into words and which very common words are ignored.
IF NOT EXISTS (SELECT 1 FROM sys.fulltext_indexes WHERE object_id = OBJECT_ID('dbo.Events'))
    CREATE FULLTEXT INDEX ON dbo.Events (Title LANGUAGE 1033, Description LANGUAGE 1033)
        KEY INDEX PK_Events
        ON EventCatalog
        WITH CHANGE_TRACKING AUTO;
GO

IF NOT EXISTS (SELECT 1 FROM sys.fulltext_indexes WHERE object_id = OBJECT_ID('dbo.Venues'))
    CREATE FULLTEXT INDEX ON dbo.Venues (Name LANGUAGE 1033)
        KEY INDEX PK_Venues
        ON EventCatalog
        WITH CHANGE_TRACKING AUTO;
GO

IF NOT EXISTS (SELECT 1 FROM sys.fulltext_indexes WHERE object_id = OBJECT_ID('dbo.Performers'))
    CREATE FULLTEXT INDEX ON dbo.Performers (Name LANGUAGE 1033)
        KEY INDEX PK_Performers
        ON EventCatalog
        WITH CHANGE_TRACKING AUTO;
GO

------------------------------------------------------------------------------------------------------------
-- sp_SearchEvents
-- Upcoming events that match the text in their title or description, their venue's name, or the name of
-- one of their performers.
--
-- SQL injection: @SearchText is a parameter. It is only ever used as a VALUE handed to CONTAINS; it is never
-- joined into the text of a SQL statement. So  ' OR 1=1 --  or a UNION attack is simply searched for as
-- words, finds nothing, and returns 0 rows.
--
-- CONTAINS has its own small syntax, where " and * have a meaning. Both are removed from the text, then the
-- procedure builds the condition itself, one prefix term per word:
--     jazz blu   becomes   "jazz*" AND "blu*"   (a word starting with jazz and a word starting with blu)
-- Everything else the user types stays inside the quotes, where it is only text.
------------------------------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_SearchEvents
    @SearchText NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @CleanText NVARCHAR(100);
    DECLARE @Condition NVARCHAR(1000);

    SET @CleanText = ISNULL(@SearchText, '');
    SET @CleanText = REPLACE(@CleanText, '"', ' ');
    SET @CleanText = REPLACE(@CleanText, '*', ' ');
    SET @CleanText = TRIM(@CleanText);

    -- Nothing to search for: return no rows. (CONTAINS raises an error on an empty condition.)
    IF @CleanText = ''
        RETURN;

    -- STRING_SPLIT cuts the text into one row per word; STRING_AGG joins them again with AND in between.
    SELECT @Condition = STRING_AGG('"' + value + '*"', ' AND ')
    FROM STRING_SPLIT(@CleanText, ' ')
    WHERE value <> '';

    WITH Matches AS
    (
        -- The text is in the event's title or description
        SELECT e.EventID
        FROM dbo.Events AS e
        WHERE CONTAINS((e.Title, e.Description), @Condition)

        UNION

        -- The text is in the venue's name
        SELECT e.EventID
        FROM dbo.Events AS e
        JOIN dbo.Venues AS v ON v.VenueID = e.VenueID
        WHERE CONTAINS(v.Name, @Condition)

        UNION

        -- The text is in the name of a performer booked on the event
        SELECT ep.EventID
        FROM dbo.EventPerformers AS ep
        JOIN dbo.Performers      AS p ON p.PerformerID = ep.PerformerID
        WHERE CONTAINS(p.Name, @Condition)
    )
    SELECT TOP (50)
        e.EventID,
        e.Title,
        e.StartTime,
        e.EndTime,
        e.Capacity - e.ReservedCount AS PlacesLeft,
        c.Name AS CategoryName,
        v.Name AS VenueName,
        a.Name AS AreaName
    FROM Matches        AS m
    JOIN dbo.Events     AS e ON e.EventID    = m.EventID
    JOIN dbo.Categories AS c ON c.CategoryID = e.CategoryID
    JOIN dbo.Venues     AS v ON v.VenueID    = e.VenueID
    JOIN dbo.Areas      AS a ON a.AreaID     = v.AreaID
    WHERE e.Status = 'Active'
      AND e.StartTime > SYSDATETIME()      -- upcoming events only
    ORDER BY e.StartTime, e.Title;
END
GO

PRINT '08_fulltext.sql: catalog, 3 full-text indexes and sp_SearchEvents created.';
GO
