-- 06_triggers.sql
-- Two rules that must hold no matter which procedure (or person in SSMS) changes the data.
--
-- Inside a trigger, "inserted" holds the new rows and "deleted" holds the old rows of the statement that
-- fired it. One statement can change many rows, so both triggers work on sets, never on a single row.

USE EventDiscovery;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

------------------------------------------------------------------------------------------------------------
-- trg_ReviewScores_AvgRating
-- Rule 9: a venue's AvgRating always matches the venue-aspect scores (Service, Location) of its reviews.
--
-- AvgRating is a stored copy of a calculation, kept so that lists and rankings do not have to join four
-- tables every time. A copy can go stale; this trigger is what stops that. It runs inside the transaction
-- of the statement that changed the scores, so the scores and the rating are committed together.
------------------------------------------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.trg_ReviewScores_AvgRating
ON dbo.ReviewScores
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    -- The venues whose scores were touched. ReviewScores -> Reviews -> Events gives the venue.
    -- UNION removes duplicates, so each venue is recalculated once.
    DECLARE @ChangedVenues TABLE (VenueID INT PRIMARY KEY);

    INSERT INTO @ChangedVenues (VenueID)
    SELECT e.VenueID
    FROM inserted    AS i
    JOIN dbo.Reviews AS r ON r.ReviewID = i.ReviewID
    JOIN dbo.Events  AS e ON e.EventID  = r.EventID
    UNION
    SELECT e.VenueID
    FROM deleted     AS d
    JOIN dbo.Reviews AS r ON r.ReviewID = d.ReviewID
    JOIN dbo.Events  AS e ON e.EventID  = r.EventID;

    -- Recalculate from all the venue's scores, not "old average plus the new score":
    -- a full recalculation is right for inserts, updates and deletes alike.
    WITH VenueAverages AS
    (
        SELECT e.VenueID, AVG(CAST(rs.Score AS DECIMAL(5,2))) AS AverageScore
        FROM dbo.ReviewScores  AS rs
        JOIN dbo.ReviewAspects AS a ON a.AspectID = rs.AspectID
        JOIN dbo.Reviews       AS r ON r.ReviewID = rs.ReviewID
        JOIN dbo.Events        AS e ON e.EventID  = r.EventID
        JOIN @ChangedVenues    AS cv ON cv.VenueID = e.VenueID
        WHERE a.AppliesTo = 'Venue'
        GROUP BY e.VenueID
    )
    UPDATE v
    SET v.AvgRating = va.AverageScore
    FROM dbo.Venues     AS v
    JOIN @ChangedVenues AS cv ON cv.VenueID = v.VenueID
    LEFT JOIN VenueAverages AS va ON va.VenueID = v.VenueID;   -- LEFT JOIN: no scores left -> AvgRating NULL
END
GO

------------------------------------------------------------------------------------------------------------
-- trg_EventPerformers_NoOverlap
-- Rule 6: a performer cannot be booked on two events that overlap in time.
--
-- A CHECK constraint cannot do this, because it only sees the row being written and this rule compares
-- the row with OTHER rows. Two time ranges overlap when each one starts before the other ends.
-- A cancelled event does not block the performer.
--
-- The THROW cancels the INSERT and rolls back the transaction it was part of.
------------------------------------------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.trg_EventPerformers_NoOverlap
ON dbo.EventPerformers
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1
               FROM inserted            AS i
               JOIN dbo.Events          AS newEvent   ON newEvent.EventID   = i.EventID
               JOIN dbo.EventPerformers AS other      ON other.PerformerID  = i.PerformerID
                                                     AND other.EventID     <> i.EventID
               JOIN dbo.Events          AS otherEvent ON otherEvent.EventID = other.EventID
               WHERE newEvent.Status   = 'Active'
                 AND otherEvent.Status = 'Active'
                 AND newEvent.StartTime   < otherEvent.EndTime
                 AND otherEvent.StartTime < newEvent.EndTime)
        THROW 50307, 'The performer is booked on an overlapping event.', 1;
END
GO

PRINT '06_triggers.sql: 2 triggers created.';
GO
