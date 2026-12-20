-- 05_procedures_read.sql
-- Procedures that only read. The app has no SELECT permission on the tables, so every list or page
-- it shows comes from one of these.
--
--   Checks (used inside other procedures, not called by the app)
--     sp_CheckVenueOwner        stops unless the user owns the venue
--     sp_CheckListingFeePaid    stops unless the venue paid this month's listing fee
--
--   Lists for dropdowns
--     sp_GetAreas, sp_GetCategories, sp_GetPerformers, sp_GetReviewAspects
--
--   Signing in
--     sp_SignIn                 email + password (accounts created on the sign-up page)
--     sp_GetUserByEmail         "sign in as", email only (accounts with no password: demo, business, admin)
--
--   Visitor pages
--     sp_GetEventsToday         Today page
--     sp_GetEventDetails        Event page
--     sp_GetEventPerformers     Event page
--     sp_GetMyReservations      My reservations page (key query on the large table)
--     sp_GetMyNotifications     My reservations page
--     sp_GetReviewableEvents    Reviews page
--     sp_GetVenueReviews        Event page (what people said about the venue)
--
--   Owner pages
--     sp_GetOwnerVenues
--     sp_GetVenueEvents
--     sp_GetEventAttendees      (key query on the large table)
--
--   Admin page
--     sp_TopVenuesByCategory
--     sp_RevenueReport
--
-- sp_SearchEvents is in 08_fulltext.sql, next to the full-text indexes it needs.
-- The error numbers are listed at the top of 05_procedures_write.sql.

USE EventDiscovery;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

------------------------------------------------------------------------------------------------------------
-- Checks
-- Rule 2 (only the owner, only while the listing fee is paid) is written once here.
-- Each owner procedure calls these with EXEC; if a check fails, its THROW stops the calling procedure too.
------------------------------------------------------------------------------------------------------------

CREATE OR ALTER PROCEDURE dbo.sp_CheckVenueOwner
    @OwnerID INT,
    @VenueID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @RealOwnerID INT;

    SELECT @RealOwnerID = OwnerID
    FROM dbo.Venues
    WHERE VenueID = @VenueID;

    IF @RealOwnerID IS NULL
        THROW 50102, 'Venue not found.', 1;

    -- The NULL test matters: NULL <> 5 is not true, so without it a missing @OwnerID would pass.
    IF @OwnerID IS NULL OR @OwnerID <> @RealOwnerID
        THROW 50201, 'Only the owner of the venue can do this.', 1;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_CheckListingFeePaid
    @VenueID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ThisMonth DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);

    IF NOT EXISTS (SELECT 1
                   FROM dbo.Payments
                   WHERE VenueID     = @VenueID
                     AND PaymentType = 'ListingFee'
                     AND PeriodMonth = @ThisMonth)
        THROW 50202, 'The listing fee for this month is not paid.', 1;
END
GO

------------------------------------------------------------------------------------------------------------
-- Lists for dropdowns
------------------------------------------------------------------------------------------------------------

CREATE OR ALTER PROCEDURE dbo.sp_GetAreas
AS
BEGIN
    SET NOCOUNT ON;

    SELECT AreaID, Name
    FROM dbo.Areas
    ORDER BY Name;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_GetCategories
AS
BEGIN
    SET NOCOUNT ON;

    SELECT CategoryID, Name
    FROM dbo.Categories
    ORDER BY Name;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_GetPerformers
AS
BEGIN
    SET NOCOUNT ON;

    SELECT p.PerformerID, p.Name, pt.Name AS PerformanceType
    FROM dbo.Performers       AS p
    JOIN dbo.PerformanceTypes AS pt ON pt.PerformanceTypeID = p.PerformanceTypeID
    ORDER BY p.Name;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_GetReviewAspects
AS
BEGIN
    SET NOCOUNT ON;

    SELECT AspectID, Name, AppliesTo
    FROM dbo.ReviewAspects
    ORDER BY AspectID;
END
GO

------------------------------------------------------------------------------------------------------------
-- Signing in
------------------------------------------------------------------------------------------------------------

-- sp_SignIn: an account created on the sign-up page (sp_RegisterUser).
-- Hashes the typed password with the account's own salt and compares it with the stored hash.
-- One message for every failure (unknown email, account without a password, wrong password), so the page
-- does not tell a stranger which part was wrong.
CREATE OR ALTER PROCEDURE dbo.sp_SignIn
    @Email    NVARCHAR(255),
    @Password NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @UserID     INT;
    DECLARE @StoredHash BINARY(64);
    DECLARE @Salt       BINARY(16);
    DECLARE @TypedHash  BINARY(64);

    SELECT @UserID     = UserID,
           @StoredHash = PasswordHash,
           @Salt       = PasswordSalt
    FROM dbo.Users
    WHERE Email = TRIM(@Email);

    SET @TypedHash = dbo.fn_HashPassword(@Password, @Salt);

    -- The NULL tests matter: a NULL password (or no account, so no salt) gives a NULL hash, and
    -- NULL <> @StoredHash is not true. Without them, an empty password would let anyone in.
    IF @StoredHash IS NULL OR @TypedHash IS NULL OR @TypedHash <> @StoredHash
        THROW 50401, 'Email or password is incorrect.', 1;

    -- Never the hash or the salt.
    SELECT UserID, Name, Username, Email, Role
    FROM dbo.Users
    WHERE UserID = @UserID;
END
GO

-- sp_GetUserByEmail: "sign in as", the email alone picks the account. Kept for the accounts that have no
-- password: the generated demo accounts, and the business and admin accounts (unchanged for now).
-- An account that has a password is refused here; otherwise this would be a way around the password.
-- Returns no row when the email is unknown; the API answers "not found".
CREATE OR ALTER PROCEDURE dbo.sp_GetUserByEmail
    @Email NVARCHAR(255)
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM dbo.Users WHERE Email = @Email AND PasswordHash IS NOT NULL)
        THROW 50402, 'This account has a password. Sign in with your password.', 1;

    SELECT UserID, Name, Username, Email, Role
    FROM dbo.Users
    WHERE Email = @Email;
END
GO

------------------------------------------------------------------------------------------------------------
-- Visitor pages
------------------------------------------------------------------------------------------------------------

-- fn_EventsToday picks the rows; this procedure adds the order: featured events first, then by start time.
-- The Sort in its plan is this ORDER BY. No index can provide it, because "featured first" depends on the
-- current time, and it only sorts the few events of one area.
CREATE OR ALTER PROCEDURE dbo.sp_GetEventsToday
    @AreaID     INT,
    @CategoryID INT = NULL      -- NULL means every category
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        EventID,
        Title,
        StartTime,
        EndTime,
        Capacity - ReservedCount AS PlacesLeft,
        CategoryName,
        VenueName,
        AvgRating,
        CAST(CASE WHEN FeaturedUntil > SYSDATETIME() THEN 1 ELSE 0 END AS BIT) AS IsFeatured
    FROM dbo.fn_EventsToday(@AreaID, @CategoryID)
    ORDER BY IsFeatured DESC, StartTime, Title;
END
GO

-- RowVer is returned so the owner's edit form can send it back to sp_UpdateEvent.
CREATE OR ALTER PROCEDURE dbo.sp_GetEventDetails
    @EventID INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        e.EventID,
        e.Title,
        e.Description,
        e.StartTime,
        e.EndTime,
        e.Capacity,
        e.ReservedCount,
        e.Capacity - e.ReservedCount AS PlacesLeft,
        e.Status,
        e.CancelledAt,
        e.FeaturedUntil,
        e.RowVer,
        c.CategoryID,
        c.Name AS CategoryName,
        v.VenueID,
        v.Name AS VenueName,
        v.Address,
        v.AvgRating,
        v.OwnerID,
        a.Name AS AreaName
    FROM dbo.Events     AS e
    JOIN dbo.Categories AS c ON c.CategoryID = e.CategoryID
    JOIN dbo.Venues     AS v ON v.VenueID    = e.VenueID
    JOIN dbo.Areas      AS a ON a.AreaID     = v.AreaID
    WHERE e.EventID = @EventID;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_GetEventPerformers
    @EventID INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT p.PerformerID, p.Name, pt.Name AS PerformanceType, ep.HostingFee
    FROM dbo.EventPerformers  AS ep
    JOIN dbo.Performers       AS p  ON p.PerformerID        = ep.PerformerID
    JOIN dbo.PerformanceTypes AS pt ON pt.PerformanceTypeID = p.PerformanceTypeID
    WHERE ep.EventID = @EventID
    ORDER BY p.Name;
END
GO

-- KEY QUERY 1 on Reservations (300,000 rows).
-- Index: IX_Reservations_User_Status_CreatedAt (UserID, Status, CreatedAt) INCLUDE (EventID).
-- The two equality filters are the first two key columns and the sort column is the third, so SQL Server
-- seeks to this user's rows and reads them already in order: no scan, no Sort.
-- Every Reservations column selected here is in the index, so there is no Key Lookup either.
-- Adding another Reservations column to the SELECT (CancelledAt, for example) would bring the lookup back,
-- unless the column is also added to the index's INCLUDE list.
CREATE OR ALTER PROCEDURE dbo.sp_GetMyReservations
    @UserID INT,
    @Status VARCHAR(10) = 'Active'      -- 'Active' or 'Cancelled'
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        r.ReservationID,
        r.EventID,
        r.Status,
        r.CreatedAt,
        e.Title,
        e.StartTime,
        e.EndTime,
        e.Status AS EventStatus,
        v.Name   AS VenueName
    FROM dbo.Reservations AS r
    JOIN dbo.Events       AS e ON e.EventID = r.EventID
    JOIN dbo.Venues       AS v ON v.VenueID = e.VenueID
    WHERE r.UserID = @UserID
      AND r.Status = @Status
    ORDER BY r.CreatedAt DESC;
END
GO

-- A notification has no UserID of its own: it belongs to a reservation, and the reservation has the user.
CREATE OR ALTER PROCEDURE dbo.sp_GetMyNotifications
    @UserID INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT n.NotificationID, n.Message, n.CreatedAt, n.IsRead, r.EventID
    FROM dbo.Notifications AS n
    JOIN dbo.Reservations  AS r ON r.ReservationID = n.ReservationID
    WHERE r.UserID = @UserID
    ORDER BY n.CreatedAt DESC, n.NotificationID DESC;
END
GO

-- Events the user attended and has not reviewed yet.
-- "Attended" means: an active reservation on an event that was not cancelled and has ended.
CREATE OR ALTER PROCEDURE dbo.sp_GetReviewableEvents
    @UserID INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT e.EventID, e.Title, e.EndTime, v.Name AS VenueName
    FROM dbo.Reservations AS r
    JOIN dbo.Events       AS e ON e.EventID = r.EventID
    JOIN dbo.Venues       AS v ON v.VenueID = e.VenueID
    WHERE r.UserID = @UserID
      AND r.Status = 'Active'
      AND e.Status = 'Active'
      AND e.EndTime < SYSDATETIME()
      AND NOT EXISTS (SELECT 1
                      FROM dbo.Reviews AS rv
                      WHERE rv.EventID = r.EventID
                        AND rv.UserID  = r.UserID)
    ORDER BY e.EndTime DESC;
END
GO

-- The newest reviews of one venue, from all of its events, for anyone to read (guests too).
-- Only the Username is shown: Name and Email stay private.
--
-- ReviewScores stores one row per aspect, so a review has four score rows. GROUP BY r.ReviewID folds them
-- back into one row, and each MAX(CASE ...) keeps the score of one aspect (the other three rows give NULL,
-- and MAX ignores NULL). That turns the four rows into four columns.
-- ReviewID is the second sort column so that two reviews written in the same second always come out in
-- the same order.
CREATE OR ALTER PROCEDURE dbo.sp_GetVenueReviews
    @VenueID INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT TOP (10)
        r.ReviewID,
        r.CreatedAt,
        r.Comment,
        u.Username,
        e.EventID,
        e.Title AS EventTitle,
        MAX(CASE WHEN a.Name = 'Atmosphere'  THEN rs.Score END) AS AtmosphereScore,
        MAX(CASE WHEN a.Name = 'Performance' THEN rs.Score END) AS PerformanceScore,
        MAX(CASE WHEN a.Name = 'Service'     THEN rs.Score END) AS ServiceScore,
        MAX(CASE WHEN a.Name = 'Location'    THEN rs.Score END) AS LocationScore
    FROM dbo.Events        AS e
    JOIN dbo.Reviews       AS r  ON r.EventID   = e.EventID
    JOIN dbo.Users         AS u  ON u.UserID    = r.UserID
    JOIN dbo.ReviewScores  AS rs ON rs.ReviewID = r.ReviewID
    JOIN dbo.ReviewAspects AS a  ON a.AspectID  = rs.AspectID
    WHERE e.VenueID = @VenueID
    GROUP BY r.ReviewID, r.CreatedAt, r.Comment, u.Username, e.EventID, e.Title
    ORDER BY r.CreatedAt DESC, r.ReviewID DESC;
END
GO

------------------------------------------------------------------------------------------------------------
-- Owner pages
------------------------------------------------------------------------------------------------------------

-- ListingFeePaid tells the page whether to show the "Pay listing fee" button.
CREATE OR ALTER PROCEDURE dbo.sp_GetOwnerVenues
    @OwnerID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ThisMonth DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);

    SELECT
        v.VenueID,
        v.Name,
        v.Address,
        a.Name AS AreaName,
        v.AvgRating,
        CAST(CASE WHEN p.PaymentID IS NULL THEN 0 ELSE 1 END AS BIT) AS ListingFeePaid
    FROM dbo.Venues AS v
    JOIN dbo.Areas  AS a ON a.AreaID = v.AreaID
    LEFT JOIN dbo.Payments AS p ON p.VenueID     = v.VenueID
                               AND p.PaymentType = 'ListingFee'
                               AND p.PeriodMonth = @ThisMonth
    WHERE v.OwnerID = @OwnerID
    ORDER BY v.Name;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_GetVenueEvents
    @OwnerID INT,
    @VenueID INT
AS
BEGIN
    SET NOCOUNT ON;

    EXEC dbo.sp_CheckVenueOwner @OwnerID = @OwnerID, @VenueID = @VenueID;

    SELECT
        e.EventID,
        e.Title,
        e.StartTime,
        e.EndTime,
        e.Capacity,
        e.ReservedCount,
        e.Status,
        e.FeaturedUntil,
        e.RowVer,
        c.Name AS CategoryName
    FROM dbo.Events     AS e
    JOIN dbo.Categories AS c ON c.CategoryID = e.CategoryID
    WHERE e.VenueID = @VenueID
    ORDER BY e.StartTime DESC;
END
GO

-- KEY QUERY 2 on Reservations (300,000 rows).
-- Index: IX_Reservations_Event_CreatedAt_Active (EventID, CreatedAt) INCLUDE (UserID) WHERE Status = 'Active'.
-- The index only holds active reservations, so Status needs no key column: the seek is on EventID and the
-- rows come back already sorted by CreatedAt. 'Active' is written as a constant (not a parameter) on purpose:
-- SQL Server can only pick a filtered index when it can see the filter value while compiling.
--
-- OPTION (LOOP JOIN): the index already returns the attendees in CreatedAt order. A nested loops join keeps
-- that order while it fetches each attendee's name from Users by primary key, so no Sort is needed.
-- Left alone, SQL Server picked a merge join here: it scanned all 20,000 users and sorted twice. That is a
-- few page reads cheaper today, but its cost grows with the size of Users, while the loop join's cost only
-- depends on the number of attendees of one event.
CREATE OR ALTER PROCEDURE dbo.sp_GetEventAttendees
    @OwnerID INT,
    @EventID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @VenueID INT;

    SELECT @VenueID = VenueID
    FROM dbo.Events
    WHERE EventID = @EventID;

    IF @VenueID IS NULL
        THROW 50101, 'Event not found.', 1;

    EXEC dbo.sp_CheckVenueOwner @OwnerID = @OwnerID, @VenueID = @VenueID;

    SELECT r.ReservationID, r.CreatedAt, u.UserID, u.Name, u.Email
    FROM dbo.Reservations AS r
    JOIN dbo.Users        AS u ON u.UserID = r.UserID
    WHERE r.EventID = @EventID
      AND r.Status  = 'Active'
    ORDER BY r.CreatedAt
    OPTION (LOOP JOIN);
END
GO

------------------------------------------------------------------------------------------------------------
-- Admin page
------------------------------------------------------------------------------------------------------------

-- The best-rated venues of each category (a venue counts for a category when it hosts events of it).
--   DENSE_RANK gives venues with the same rating the same rank: 1, 1, 2 (not 1, 1, 3 as RANK would).
--   ROW_NUMBER numbers the rows 1, 2, 3... with no ties, so "the top 3" is always exactly 3 rows.
-- PARTITION BY restarts both counters for each category.
CREATE OR ALTER PROCEDURE dbo.sp_TopVenuesByCategory
    @TopN INT = 3
AS
BEGIN
    SET NOCOUNT ON;

    WITH VenueCategories AS
    (
        -- One row per venue per category it hosts
        SELECT DISTINCT e.CategoryID, e.VenueID
        FROM dbo.Events AS e
        WHERE e.Status = 'Active'
    ),
    RankedVenues AS
    (
        SELECT
            c.Name AS CategoryName,
            v.VenueID,
            v.Name AS VenueName,
            v.AvgRating,
            DENSE_RANK() OVER (PARTITION BY vc.CategoryID ORDER BY v.AvgRating DESC)         AS RatingRank,
            ROW_NUMBER() OVER (PARTITION BY vc.CategoryID ORDER BY v.AvgRating DESC, v.Name) AS RowNumber
        FROM VenueCategories AS vc
        JOIN dbo.Venues      AS v ON v.VenueID    = vc.VenueID
        JOIN dbo.Categories  AS c ON c.CategoryID = vc.CategoryID
        WHERE v.AvgRating IS NOT NULL
    )
    SELECT CategoryName, RatingRank, VenueID, VenueName, AvgRating
    FROM RankedVenues
    WHERE RowNumber <= @TopN
    ORDER BY CategoryName, RowNumber;
END
GO

-- Revenue per month and per stream, with a running total for each stream.
-- SUM(...) OVER (... ORDER BY RevenueMonth) adds up this month and all the months before it.
-- PARTITION BY PaymentType keeps one running total per stream.
-- (YEAR and MONTH on PaidAt are fine here: they build the group, they are not a filter that an index could serve.)
CREATE OR ALTER PROCEDURE dbo.sp_RevenueReport
AS
BEGIN
    SET NOCOUNT ON;

    WITH MonthlyRevenue AS
    (
        SELECT
            DATEFROMPARTS(YEAR(PaidAt), MONTH(PaidAt), 1) AS RevenueMonth,
            PaymentType,
            COUNT(*)    AS PaymentCount,
            SUM(Amount) AS MonthTotal
        FROM dbo.Payments
        GROUP BY DATEFROMPARTS(YEAR(PaidAt), MONTH(PaidAt), 1), PaymentType
    )
    SELECT
        RevenueMonth,
        PaymentType,
        PaymentCount,
        MonthTotal,
        SUM(MonthTotal) OVER (PARTITION BY PaymentType
                              ORDER BY RevenueMonth
                              ROWS UNBOUNDED PRECEDING) AS RunningTotal
    FROM MonthlyRevenue
    ORDER BY PaymentType, RevenueMonth;
END
GO

PRINT '05_procedures_read.sql: 20 procedures created.';
GO
