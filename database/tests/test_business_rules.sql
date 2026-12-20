-- test_business_rules.sql
-- Tries to break each of the nine business rules and prints PASS when the database refuses.
-- Run it in one window after the database is built. It leaves no trace: every test runs inside a
-- transaction that is rolled back.
--
-- How each test works:
--     BEGIN TRAN                      so nothing the test does is kept
--         (optional setup)
--         BEGIN TRY   try the forbidden thing; reaching the next line means it was accepted -> FAIL
--         BEGIN CATCH compare the error number with the expected one -> PASS
--     ROLLBACK                        (the procedures roll back themselves on an error, hence the IF)
--
-- Errors 50xxx come from the procedures and triggers. 547 is a CHECK or FOREIGN KEY constraint.
-- 2601 is a duplicate in a unique index.
--
-- The IDs below follow from how 03_seed.sql lays out the data.

USE EventDiscovery;
GO
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

DECLARE @Owner1          INT = 2;      -- owns venue 1
DECLARE @OtherOwner      INT = 3;      -- owns venue 2, not venue 1
DECLARE @Owner3          INT = 4;      -- owns venue 3
DECLARE @Venue1          INT = 1;
DECLARE @EventPast       INT = 1;      -- venue 1, thirty days ago
DECLARE @EventTomorrow   INT = 8;      -- venue 1, tomorrow 19:00 to 22:00
DECLARE @EventCancelled  INT = 20;     -- venue 2, cancelled
DECLARE @EventVenue3     INT = 28;     -- venue 3, tomorrow 21:00 to 00:00 (overlaps event 8)
DECLARE @Performer1      INT = 1;      -- already booked on event 8
DECLARE @FreePerformer   INT = 251;    -- has no booking at all
DECLARE @Attendee        INT = 1152;   -- has an active reservation on event 8
DECLARE @FreeVisitor     INT = 5000;   -- has no reservation on event 1 or 8
DECLARE @Reviewer        INT = 102;    -- attended event 1 and already reviewed it
DECLARE @NotYetReviewed  INT = 131;    -- attended event 1, no review yet

DECLARE @Tomorrow20 DATETIME2(0) = DATEADD(HOUR, 20, CAST(CAST(DATEADD(DAY, 1, SYSDATETIME()) AS DATE) AS DATETIME2(0)));
DECLARE @Tomorrow22 DATETIME2(0) = DATEADD(HOUR, 2, @Tomorrow20);
DECLARE @ThisMonth  DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);

DECLARE @Number        INT;
DECLARE @Before        DECIMAL(3,2);
DECLARE @After         DECIMAL(3,2);
DECLARE @Expected      DECIMAL(3,2);
DECLARE @ReservationID INT;
DECLARE @RowVer        BINARY(8);

------------------------------------------------------------------------------------------------------------
PRINT '';
PRINT 'RULE 1: an event ends after it starts and belongs to an existing venue';
------------------------------------------------------------------------------------------------------------
BEGIN TRAN;
BEGIN TRY
    EXEC dbo.sp_PostEvent @OwnerID = @Owner1, @VenueID = @Venue1, @CategoryID = 1, @Title = N'Ends before it starts',
         @Description = NULL, @StartTime = @Tomorrow22, @EndTime = @Tomorrow20, @Capacity = 50;
    PRINT 'FAIL  sp_PostEvent accepted an event that ends before it starts';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50002, 'PASS  ', 'FAIL  '), 'sp_PostEvent, end before start -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    INSERT INTO dbo.Events (VenueID, CategoryID, Title, StartTime, EndTime, Capacity)
    VALUES (@Venue1, 1, N'Direct insert', @Tomorrow22, @Tomorrow20, 50);
    PRINT 'FAIL  a direct INSERT accepted an event that ends before it starts';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 547, 'PASS  ', 'FAIL  '), 'direct INSERT, end before start -> ', ERROR_NUMBER(), ' (CK_Events_EndAfterStart)');
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    INSERT INTO dbo.Events (VenueID, CategoryID, Title, StartTime, EndTime, Capacity)
    VALUES (99999, 1, N'No such venue', @Tomorrow20, @Tomorrow22, 50);
    PRINT 'FAIL  a direct INSERT accepted an event for a venue that does not exist';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 547, 'PASS  ', 'FAIL  '), 'direct INSERT, unknown venue -> ', ERROR_NUMBER(), ' (FK_Events_Venues)');
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

------------------------------------------------------------------------------------------------------------
PRINT '';
PRINT 'RULE 2: only the owner, and only while this month''s listing fee is paid';
------------------------------------------------------------------------------------------------------------
BEGIN TRAN;
BEGIN TRY
    EXEC dbo.sp_PostEvent @OwnerID = @OtherOwner, @VenueID = @Venue1, @CategoryID = 1, @Title = N'Not my venue',
         @Description = NULL, @StartTime = @Tomorrow20, @EndTime = @Tomorrow22, @Capacity = 50;
    PRINT 'FAIL  another owner posted an event on venue 1';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50201, 'PASS  ', 'FAIL  '), 'post by another owner -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    EXEC dbo.sp_CancelEvent @OwnerID = @OtherOwner, @EventID = @EventTomorrow;
    PRINT 'FAIL  another owner cancelled an event of venue 1';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50201, 'PASS  ', 'FAIL  '), 'cancel by another owner -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
-- Setup: remove this month's listing fee of venue 1 (rolled back afterwards).
DELETE FROM dbo.Payments WHERE VenueID = @Venue1 AND PaymentType = 'ListingFee' AND PeriodMonth = @ThisMonth;
BEGIN TRY
    EXEC dbo.sp_PostEvent @OwnerID = @Owner1, @VenueID = @Venue1, @CategoryID = 1, @Title = N'Fee not paid',
         @Description = NULL, @StartTime = @Tomorrow20, @EndTime = @Tomorrow22, @Capacity = 50;
    PRINT 'FAIL  the owner posted an event without paying the listing fee';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50202, 'PASS  ', 'FAIL  '), 'post without the listing fee -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    SELECT @Number = COUNT(*) FROM dbo.Events WHERE VenueID = @Venue1;
    EXEC dbo.sp_PostEvent @OwnerID = @Owner1, @VenueID = @Venue1, @CategoryID = 1, @Title = N'A valid event',
         @Description = NULL, @StartTime = @Tomorrow20, @EndTime = @Tomorrow22, @Capacity = 50;
    IF (SELECT COUNT(*) FROM dbo.Events WHERE VenueID = @Venue1) = @Number + 1
        PRINT 'PASS  the owner with a paid fee posted an event';
    ELSE
        PRINT 'FAIL  sp_PostEvent returned without adding the event';
END TRY
BEGIN CATCH
    PRINT CONCAT('FAIL  a valid post was refused -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

------------------------------------------------------------------------------------------------------------
PRINT '';
PRINT 'RULE 3: an event is never overbooked';
------------------------------------------------------------------------------------------------------------
BEGIN TRAN;
-- Setup: make event 8 full.
UPDATE dbo.Events SET Capacity = ReservedCount WHERE EventID = @EventTomorrow;
BEGIN TRY
    EXEC dbo.sp_ReserveSpot @UserID = @FreeVisitor, @EventID = @EventTomorrow;
    PRINT 'FAIL  a reservation was accepted on a full event';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50303, 'PASS  ', 'FAIL  '), 'reserve on a full event -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    UPDATE dbo.Events SET ReservedCount = Capacity + 1 WHERE EventID = @EventTomorrow;
    PRINT 'FAIL  a direct UPDATE pushed ReservedCount above Capacity';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 547, 'PASS  ', 'FAIL  '), 'direct UPDATE above capacity -> ', ERROR_NUMBER(), ' (CK_Events_ReservedCount)');
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

------------------------------------------------------------------------------------------------------------
PRINT '';
PRINT 'RULE 4: one active reservation per user per event; none on past or cancelled events; history kept';
------------------------------------------------------------------------------------------------------------
BEGIN TRAN;
BEGIN TRY
    EXEC dbo.sp_ReserveSpot @UserID = @Attendee, @EventID = @EventTomorrow;
    PRINT 'FAIL  the same user reserved the same event twice';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50304, 'PASS  ', 'FAIL  '), 'second reservation, same user -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    INSERT INTO dbo.Reservations (EventID, UserID) VALUES (@EventTomorrow, @Attendee);
    PRINT 'FAIL  a direct INSERT created a second active reservation';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 2601, 'PASS  ', 'FAIL  '), 'direct INSERT of a duplicate -> ', ERROR_NUMBER(), ' (UQ_Reservations_ActiveUserEvent)');
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    EXEC dbo.sp_ReserveSpot @UserID = @FreeVisitor, @EventID = @EventPast;
    PRINT 'FAIL  a reservation was accepted on a past event';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50302, 'PASS  ', 'FAIL  '), 'reserve on a past event -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    EXEC dbo.sp_ReserveSpot @UserID = @FreeVisitor, @EventID = @EventCancelled;
    PRINT 'FAIL  a reservation was accepted on a cancelled event';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50301, 'PASS  ', 'FAIL  '), 'reserve on a cancelled event -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    SELECT @ReservationID = ReservationID
    FROM dbo.Reservations
    WHERE EventID = @EventTomorrow AND UserID = @Attendee AND Status = 'Active';

    SELECT @Number = ReservedCount FROM dbo.Events WHERE EventID = @EventTomorrow;

    EXEC dbo.sp_CancelReservation @UserID = @Attendee, @ReservationID = @ReservationID;

    IF EXISTS (SELECT 1 FROM dbo.Reservations
               WHERE ReservationID = @ReservationID AND Status = 'Cancelled' AND CancelledAt IS NOT NULL)
       AND (SELECT ReservedCount FROM dbo.Events WHERE EventID = @EventTomorrow) = @Number - 1
        PRINT 'PASS  cancelling a reservation keeps the row (Cancelled + date) and frees one place';
    ELSE
        PRINT 'FAIL  after sp_CancelReservation the row or the count is wrong';
END TRY
BEGIN CATCH
    PRINT CONCAT('FAIL  a valid cancellation was refused -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    SELECT @ReservationID = ReservationID
    FROM dbo.Reservations
    WHERE EventID = @EventTomorrow AND UserID = @Attendee AND Status = 'Active';

    EXEC dbo.sp_CancelReservation @UserID = @FreeVisitor, @ReservationID = @ReservationID;
    PRINT 'FAIL  a user cancelled someone else''s reservation';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50203, 'PASS  ', 'FAIL  '), 'cancel another user''s reservation -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

------------------------------------------------------------------------------------------------------------
PRINT '';
PRINT 'RULE 5: cancelling an event cancels its reservations and notifies each user';
------------------------------------------------------------------------------------------------------------
BEGIN TRAN;
BEGIN TRY
    SELECT @Number = COUNT(*) FROM dbo.Reservations WHERE EventID = @EventTomorrow AND Status = 'Active';

    EXEC dbo.sp_CancelEvent @OwnerID = @Owner1, @EventID = @EventTomorrow;

    IF EXISTS (SELECT 1 FROM dbo.Events
               WHERE EventID = @EventTomorrow AND Status = 'Cancelled' AND CancelledAt IS NOT NULL AND ReservedCount = 0)
       AND NOT EXISTS (SELECT 1 FROM dbo.Reservations WHERE EventID = @EventTomorrow AND Status = 'Active')
       AND (SELECT COUNT(*)
            FROM dbo.Notifications AS n
            JOIN dbo.Reservations  AS r ON r.ReservationID = n.ReservationID
            WHERE r.EventID = @EventTomorrow) = @Number
        PRINT CONCAT('PASS  event cancelled, ', @Number, ' reservations cancelled, ', @Number, ' notifications created');
    ELSE
        PRINT 'FAIL  after sp_CancelEvent the event, reservations or notifications are wrong';
END TRY
BEGIN CATCH
    PRINT CONCAT('FAIL  a valid cancel was refused -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
PRINT '      (the all-or-nothing part is shown by test_cancel_rollback.sql)';

------------------------------------------------------------------------------------------------------------
PRINT '';
PRINT 'RULE 6: a performer cannot be booked on two overlapping events';
------------------------------------------------------------------------------------------------------------
BEGIN TRAN;
BEGIN TRY
    EXEC dbo.sp_BookPerformer @OwnerID = @Owner3, @EventID = @EventVenue3, @PerformerID = @Performer1, @HostingFee = 60;
    PRINT 'FAIL  sp_BookPerformer double-booked a performer';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50307, 'PASS  ', 'FAIL  '), 'sp_BookPerformer, overlapping event -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    INSERT INTO dbo.EventPerformers (EventID, PerformerID, HostingFee) VALUES (@EventVenue3, @Performer1, 60);
    PRINT 'FAIL  a direct INSERT double-booked a performer';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50307, 'PASS  ', 'FAIL  '), 'direct INSERT, overlapping event -> ', ERROR_NUMBER(), ' (trg_EventPerformers_NoOverlap)');
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    EXEC dbo.sp_BookPerformer @OwnerID = @Owner1, @EventID = @EventTomorrow, @PerformerID = @FreePerformer, @HostingFee = 80;

    IF EXISTS (SELECT 1 FROM dbo.EventPerformers WHERE EventID = @EventTomorrow AND PerformerID = @FreePerformer)
       AND EXISTS (SELECT 1 FROM dbo.Payments
                   WHERE EventID = @EventTomorrow AND PerformerID = @FreePerformer
                     AND PaymentType = 'HostingFee' AND Amount = 80)
        PRINT 'PASS  a free performer was booked and the hosting fee payment was recorded';
    ELSE
        PRINT 'FAIL  after sp_BookPerformer the booking or the payment is missing';
END TRY
BEGIN CATCH
    PRINT CONCAT('FAIL  a valid booking was refused -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

------------------------------------------------------------------------------------------------------------
PRINT '';
PRINT 'RULE 7: one review per user per event, only after attending, scores 1 to 5';
------------------------------------------------------------------------------------------------------------
BEGIN TRAN;
BEGIN TRY
    EXEC dbo.sp_AddReview @UserID = @FreeVisitor, @EventID = @EventPast, @Comment = N'I was not there',
         @AtmosphereScore = 5, @PerformanceScore = 5, @ServiceScore = 5, @LocationScore = 5;
    PRINT 'FAIL  a user who did not attend reviewed the event';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50204, 'PASS  ', 'FAIL  '), 'review without attending -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    EXEC dbo.sp_AddReview @UserID = @Attendee, @EventID = @EventTomorrow, @Comment = N'It has not happened yet',
         @AtmosphereScore = 5, @PerformanceScore = 5, @ServiceScore = 5, @LocationScore = 5;
    PRINT 'FAIL  an event was reviewed before it took place';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50204, 'PASS  ', 'FAIL  '), 'review before the event -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    EXEC dbo.sp_AddReview @UserID = @Reviewer, @EventID = @EventPast, @Comment = N'Second review',
         @AtmosphereScore = 5, @PerformanceScore = 5, @ServiceScore = 5, @LocationScore = 5;
    PRINT 'FAIL  the same user reviewed the same event twice';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50309, 'PASS  ', 'FAIL  '), 'second review, same user -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    EXEC dbo.sp_AddReview @UserID = @NotYetReviewed, @EventID = @EventPast, @Comment = N'Score out of range',
         @AtmosphereScore = 6, @PerformanceScore = 5, @ServiceScore = 5, @LocationScore = 5;
    PRINT 'FAIL  a score of 6 was accepted';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50005, 'PASS  ', 'FAIL  '), 'score of 6 -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    UPDATE dbo.ReviewScores SET Score = 0 WHERE ReviewID = 1 AND AspectID = 1;
    PRINT 'FAIL  a direct UPDATE accepted a score of 0';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 547, 'PASS  ', 'FAIL  '), 'direct UPDATE to a score of 0 -> ', ERROR_NUMBER(), ' (CK_ReviewScores_Score)');
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

------------------------------------------------------------------------------------------------------------
PRINT '';
PRINT 'RULE 8: one row per payment; the listing fee at most once per venue per month';
------------------------------------------------------------------------------------------------------------
BEGIN TRAN;
BEGIN TRY
    EXEC dbo.sp_PayListingFee @OwnerID = @Owner1, @VenueID = @Venue1;
    PRINT 'FAIL  the listing fee was paid twice for the same month';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50308, 'PASS  ', 'FAIL  '), 'listing fee paid twice -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    INSERT INTO dbo.Payments (PaymentType, Amount, VenueID, PeriodMonth) VALUES ('ListingFee', 100, @Venue1, @ThisMonth);
    PRINT 'FAIL  a direct INSERT paid the listing fee twice';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 2601, 'PASS  ', 'FAIL  '), 'direct INSERT of a second listing fee -> ', ERROR_NUMBER(), ' (UQ_Payments_ListingFeeMonth)');
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    INSERT INTO dbo.Payments (PaymentType, Amount, VenueID, EventID) VALUES ('FeaturedEvent', 0, @Venue1, @EventTomorrow);
    PRINT 'FAIL  a payment of zero was accepted';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 547, 'PASS  ', 'FAIL  '), 'payment with amount 0 -> ', ERROR_NUMBER(), ' (CK_Payments_Amount)');
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    INSERT INTO dbo.Payments (PaymentType, Amount, VenueID, EventID) VALUES ('HostingFee', 50, @Venue1, @EventTomorrow);
    PRINT 'FAIL  a hosting fee without a performer was accepted';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 547, 'PASS  ', 'FAIL  '), 'hosting fee without a performer -> ', ERROR_NUMBER(), ' (CK_Payments_TypeColumns)');
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

------------------------------------------------------------------------------------------------------------
PRINT '';
PRINT 'RULE 9: a venue''s AvgRating always matches its venue-aspect scores';
------------------------------------------------------------------------------------------------------------
-- Every venue: the stored AvgRating against a fresh calculation.
WITH VenueAverages AS
(
    SELECT e.VenueID, CAST(AVG(CAST(rs.Score AS DECIMAL(5,2))) AS DECIMAL(3,2)) AS AverageScore
    FROM dbo.ReviewScores  AS rs
    JOIN dbo.ReviewAspects AS a ON a.AspectID = rs.AspectID
    JOIN dbo.Reviews       AS r ON r.ReviewID = rs.ReviewID
    JOIN dbo.Events        AS e ON e.EventID  = r.EventID
    WHERE a.AppliesTo = 'Venue'
    GROUP BY e.VenueID
)
SELECT @Number = COUNT(*)
FROM dbo.Venues AS v
LEFT JOIN VenueAverages AS va ON va.VenueID = v.VenueID
WHERE ISNULL(v.AvgRating, 0) <> ISNULL(va.AverageScore, 0);

PRINT CONCAT(IIF(@Number = 0, 'PASS  ', 'FAIL  '), 'venues whose AvgRating differs from the calculation: ', @Number);

-- A new review with low venue scores must move the rating, in the same transaction.
BEGIN TRAN;
BEGIN TRY
    SELECT @Before = AvgRating FROM dbo.Venues WHERE VenueID = @Venue1;

    EXEC dbo.sp_AddReview @UserID = @NotYetReviewed, @EventID = @EventPast, @Comment = N'Rule 9 test',
         @AtmosphereScore = 5, @PerformanceScore = 5, @ServiceScore = 1, @LocationScore = 1;

    SELECT @After = AvgRating FROM dbo.Venues WHERE VenueID = @Venue1;

    SELECT @Expected = AVG(CAST(rs.Score AS DECIMAL(5,2)))
    FROM dbo.ReviewScores  AS rs
    JOIN dbo.ReviewAspects AS a ON a.AspectID = rs.AspectID
    JOIN dbo.Reviews       AS r ON r.ReviewID = rs.ReviewID
    JOIN dbo.Events        AS e ON e.EventID  = r.EventID
    WHERE a.AppliesTo = 'Venue'
      AND e.VenueID = @Venue1;

    PRINT CONCAT(IIF(@After = @Expected AND @After <> @Before, 'PASS  ', 'FAIL  '),
                 'trigger after a new review: AvgRating ', @Before, ' -> ', @After, ' (calculated: ', @Expected, ')');
END TRY
BEGIN CATCH
    PRINT CONCAT('FAIL  a valid review was refused -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

------------------------------------------------------------------------------------------------------------
PRINT '';
PRINT 'BAD INPUT: empty, negative and missing values';
------------------------------------------------------------------------------------------------------------
BEGIN TRAN;
BEGIN TRY
    EXEC dbo.sp_PostEvent @OwnerID = @Owner1, @VenueID = @Venue1, @CategoryID = 1, @Title = N'   ',
         @Description = NULL, @StartTime = @Tomorrow20, @EndTime = @Tomorrow22, @Capacity = 50;
    PRINT 'FAIL  an empty title was accepted';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50001, 'PASS  ', 'FAIL  '), 'empty title -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    EXEC dbo.sp_PostEvent @OwnerID = @Owner1, @VenueID = @Venue1, @CategoryID = 1, @Title = N'Negative capacity',
         @Description = NULL, @StartTime = @Tomorrow20, @EndTime = @Tomorrow22, @Capacity = -5;
    PRINT 'FAIL  a negative capacity was accepted';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50003, 'PASS  ', 'FAIL  '), 'negative capacity -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    EXEC dbo.sp_BookPerformer @OwnerID = @Owner1, @EventID = @EventTomorrow, @PerformerID = @FreePerformer, @HostingFee = -10;
    PRINT 'FAIL  a negative hosting fee was accepted';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50006, 'PASS  ', 'FAIL  '), 'negative hosting fee -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    EXEC dbo.sp_CancelEvent @OwnerID = NULL, @EventID = @EventTomorrow;
    PRINT 'FAIL  a missing owner id was accepted';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50201, 'PASS  ', 'FAIL  '), 'missing owner id -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    EXEC dbo.sp_ReserveSpot @UserID = @FreeVisitor, @EventID = -1;
    PRINT 'FAIL  a reservation on event -1 was accepted';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50101, 'PASS  ', 'FAIL  '), 'unknown event id -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    SELECT @RowVer = RowVer FROM dbo.Events WHERE EventID = @EventTomorrow;
    EXEC dbo.sp_UpdateEvent @OwnerID = @Owner1, @EventID = @EventTomorrow, @CategoryID = 1, @Title = N'Too small',
         @Description = NULL, @StartTime = @Tomorrow20, @EndTime = @Tomorrow22, @Capacity = 10, @RowVer = @RowVer;
    PRINT 'FAIL  the capacity was set below the number of reservations';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50310, 'PASS  ', 'FAIL  '), 'capacity below reservations -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

PRINT '';
PRINT 'Done. Every line above should start with PASS.';
GO
