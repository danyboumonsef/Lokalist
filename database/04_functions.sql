-- 04_functions.sql
-- fn_EventsToday:  today's active events in one area, optionally for one category.
-- fn_HashPassword: turns a password and its salt into the hash stored in Users.PasswordHash.

USE EventDiscovery;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- An inline table-valued function is a single SELECT with parameters, like a view that takes arguments.
-- SQL Server merges it into the query that calls it, so it costs nothing extra.
--
-- There is no ORDER BY: a function returns a set of rows, and a set has no order.
-- The procedure that calls it (sp_GetEventsToday) does the sorting.
--
-- The StartTime filter compares the column with two values (today 00:00 and tomorrow 00:00).
-- The column is left alone, so the index on StartTime can seek straight to today's rows.
-- Writing CAST(StartTime AS DATE) = today would give the same rows but force a scan of every event.
CREATE OR ALTER FUNCTION dbo.fn_EventsToday
(
    @AreaID     INT,
    @CategoryID INT     -- NULL means every category
)
RETURNS TABLE
AS
RETURN
(
    SELECT
        e.EventID,
        e.Title,
        e.StartTime,
        e.EndTime,
        e.Capacity,
        e.ReservedCount,
        e.FeaturedUntil,
        e.CategoryID,
        c.Name AS CategoryName,
        v.VenueID,
        v.Name AS VenueName,
        v.AvgRating
    FROM dbo.Events     AS e
    JOIN dbo.Venues     AS v ON v.VenueID    = e.VenueID
    JOIN dbo.Categories AS c ON c.CategoryID = e.CategoryID
    WHERE v.AreaID = @AreaID
      AND e.Status = 'Active'
      AND e.StartTime >= CAST(SYSDATETIME() AS DATE)
      AND e.StartTime <  DATEADD(DAY, 1, CAST(SYSDATETIME() AS DATE))
      AND (@CategoryID IS NULL OR e.CategoryID = @CategoryID)
);
GO

------------------------------------------------------------------------------------------------------------
-- fn_HashPassword
-- Used twice: when an account is created (sp_RegisterUser) and at every sign-in (sp_SignIn).
-- The same password with the same salt always gives the same hash, so signing in means: hash what was typed
-- with the account's salt, and compare with the stored hash. The password itself is never stored anywhere.
--
--   HASHBYTES('SHA2_512')  a one-way function: easy from password to hash, no way back from hash to password.
--   The salt               16 random bytes per account (made by sp_RegisterUser). Two accounts with the same
--                          password get different hashes, and a list of hashes computed in advance for common
--                          passwords (a "rainbow table") is useless, because it would need one list per salt.
--   10,000 rounds          SHA2_512 is fast: a stolen table could be attacked with millions of guesses per
--                          second. Hashing the result again and again makes every guess cost 10,000 hashes.
--                          This repetition is the idea behind PBKDF2, which T-SQL does not have.
--
-- A scalar function (returns one value), unlike fn_EventsToday. It contains a loop, so SQL Server cannot
-- merge it into the calling query; that does not matter here, because it is called once per sign-in.
-- The salt is made by the procedure and passed in: CRYPT_GEN_RANDOM is not allowed inside a function.
------------------------------------------------------------------------------------------------------------
CREATE OR ALTER FUNCTION dbo.fn_HashPassword
(
    @Password NVARCHAR(100),
    @Salt     BINARY(16)
)
RETURNS BINARY(64)
AS
BEGIN
    DECLARE @Rounds INT = 10000;
    DECLARE @Round  INT = 1;

    -- The password is text; HASHBYTES works on bytes. NVARCHAR uses 2 bytes per character, so 100 -> 200.
    DECLARE @Hash VARBINARY(64) = HASHBYTES('SHA2_512', @Salt + CAST(@Password AS VARBINARY(200)));

    WHILE @Round < @Rounds
    BEGIN
        SET @Hash  = HASHBYTES('SHA2_512', @Hash);
        SET @Round = @Round + 1;
    END

    RETURN @Hash;
END
GO

PRINT '04_functions.sql: fn_EventsToday and fn_HashPassword created.';
GO
