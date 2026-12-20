-- 07_indexes.sql
-- Indexes for speed. (The unique indexes that enforce rules are in 02_tables.sql.)
--
-- How each index is built:
--   KEY columns     first the columns filtered with "=", then the column the query sorts by.
--                   SQL Server jumps to the matching rows (Index Seek) and reads them already in order,
--                   so the plan needs no Sort.
--   INCLUDE columns the other columns the query reads from this table. They are stored in the index but
--                   not sorted. With them the query never goes back to the table (no Key Lookup).
--   WHERE           a filtered index only stores the rows that match, so it is smaller.
--
-- The cost: every INSERT and UPDATE on the table also has to maintain each index.
-- That is worth it here because these tables are read far more often than they are written.

USE EventDiscovery;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

------------------------------------------------------------------------------------------------------------
-- Reservations: the large table (300,000 rows)
------------------------------------------------------------------------------------------------------------

-- "My reservations" (sp_GetMyReservations, every visitor):
--     WHERE UserID = @UserID AND Status = @Status ORDER BY CreatedAt DESC
-- UserID and Status are equality filters, CreatedAt is the sort. EventID is included for the join to Events.
-- ReservationID needs no mention: the clustered key is part of every index.
DROP INDEX IF EXISTS IX_Reservations_User_Status_CreatedAt ON dbo.Reservations;
CREATE INDEX IX_Reservations_User_Status_CreatedAt
    ON dbo.Reservations (UserID, Status, CreatedAt)
    INCLUDE (EventID);

-- "An event's attendees" (sp_GetEventAttendees on the owner page; sp_CancelEvent finds the same rows):
--     WHERE EventID = @EventID AND Status = 'Active' ORDER BY CreatedAt
-- Filtered on Status = 'Active', so Status is not needed in the key and cancelled rows take no space.
DROP INDEX IF EXISTS IX_Reservations_Event_CreatedAt_Active ON dbo.Reservations;
CREATE INDEX IX_Reservations_Event_CreatedAt_Active
    ON dbo.Reservations (EventID, CreatedAt)
    INCLUDE (UserID)
    WHERE Status = 'Active';
GO

------------------------------------------------------------------------------------------------------------
-- Today's events (fn_EventsToday)
-- The query joins Events to Venues and filters both: StartTime in today, AreaID = @AreaID.
-- SQL Server can start from either side, and picks by how many rows it expects:
--   from the day:   seek today's events in IX_Events_StartTime, then find each one's venue
--   from the area:  seek the area's venues in IX_Venues_AreaID, then seek each venue's events of today
--                   in IX_Events_VenueID (VenueID is an equality, StartTime the range: equality first)
-- Both Events indexes include every column the Today page shows, so neither path needs a Key Lookup.
------------------------------------------------------------------------------------------------------------

DROP INDEX IF EXISTS IX_Events_StartTime ON dbo.Events;
CREATE INDEX IX_Events_StartTime
    ON dbo.Events (StartTime)
    INCLUDE (VenueID, CategoryID, Title, EndTime, Capacity, ReservedCount, Status, FeaturedUntil);

-- Also serves the owner page (a venue's events, newest first) and the AvgRating trigger.
DROP INDEX IF EXISTS IX_Events_VenueID ON dbo.Events;
CREATE INDEX IX_Events_VenueID
    ON dbo.Events (VenueID, StartTime)
    INCLUDE (CategoryID, Title, EndTime, Capacity, ReservedCount, Status, FeaturedUntil);

-- WHERE AreaID = @AreaID: finds the venues of one area. Name and AvgRating are shown on the Today page.
DROP INDEX IF EXISTS IX_Venues_AreaID ON dbo.Venues;
CREATE INDEX IX_Venues_AreaID
    ON dbo.Venues (AreaID)
    INCLUDE (Name, AvgRating);
GO

------------------------------------------------------------------------------------------------------------
-- Foreign-key columns used in joins
-- SQL Server creates an index for a primary key but not for a foreign key.
------------------------------------------------------------------------------------------------------------

-- A performer's bookings. The overlap trigger looks them up on every booking.
-- (The primary key starts with EventID, so it cannot be used to search by PerformerID.)
DROP INDEX IF EXISTS IX_EventPerformers_PerformerID ON dbo.EventPerformers;
CREATE INDEX IX_EventPerformers_PerformerID
    ON dbo.EventPerformers (PerformerID);

-- A reservation's notifications (sp_GetMyNotifications, sp_MarkNotificationsRead).
DROP INDEX IF EXISTS IX_Notifications_ReservationID ON dbo.Notifications;
CREATE INDEX IX_Notifications_ReservationID
    ON dbo.Notifications (ReservationID)
    INCLUDE (Message, CreatedAt, IsRead);
GO

PRINT '07_indexes.sql: 7 indexes created.';
GO
