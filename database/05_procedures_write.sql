-- 05_procedures_write.sql
-- Procedures that change data. One procedure per action.
--
--   Account:  sp_RegisterUser
--   Visitor:  sp_ReserveSpot, sp_CancelReservation, sp_MarkNotificationsRead, sp_AddReview
--   Owner:    sp_PayListingFee, sp_PostEvent, sp_UpdateEvent, sp_FeatureEvent, sp_CancelEvent, sp_BookPerformer
--
-- Every procedure has the same shape:
--
--     SET XACT_ABORT ON        any error makes the transaction impossible to commit
--     BEGIN TRY
--         BEGIN TRAN
--             checks           a broken rule does THROW, which jumps to the CATCH
--             changes
--         COMMIT
--     END TRY
--     BEGIN CATCH
--         ROLLBACK             undo everything this procedure did
--         THROW                pass the same error on to the API
--     END CATCH
--
-- ERROR NUMBERS
-- The range tells the API which HTTP status to answer with.
--
--   Wrong input (400)
--     50001  Title is required
--     50002  The event must end after it starts
--     50003  Capacity must be greater than zero
--     50004  The event must start in the future
--     50005  Each score must be between 1 and 5
--     50006  The hosting fee cannot be negative
--     50007  The username needs 3 to 30 characters: letters, digits, dots or underscores
--     50008  Enter a valid email address
--     50009  The password needs at least 8 characters, with a letter and a digit
--
--   Not found (404)
--     50101  Event not found
--     50102  Venue not found
--     50103  Reservation not found
--     50104  Performer not found
--     50105  User not found
--     50106  Category not found
--
--   Not allowed (403)
--     50201  Only the owner of the venue can do this
--     50202  The listing fee for this month is not paid
--     50203  This reservation belongs to another user
--     50204  You can only review an event you attended
--
--   Conflict with the current data (409)
--     50301  The event is cancelled
--     50302  The event has already started
--     50303  The event is full
--     50304  You already have a reservation for this event
--     50305  The reservation is already cancelled
--     50306  The event was changed by someone else (stale RowVer)
--     50307  The performer is booked on an overlapping event
--     50308  The listing fee for this month is already paid
--     50309  You already reviewed this event
--     50310  Capacity cannot be lower than the number of reservations
--     50311  The performer is already booked on this event
--     50312  The event is already featured
--     50313  An account with this email already exists
--     50314  This username is taken
--
--   Sign-in failed (401)
--     50401  Email or password is incorrect                              (sp_SignIn, in the read file)
--     50402  This account has a password. Sign in with your password    (sp_GetUserByEmail, in the read file)

USE EventDiscovery;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

------------------------------------------------------------------------------------------------------------
-- sp_RegisterUser  (Users)
-- A visitor creates an account: username, email, password. Business accounts are not created here; they are
-- unchanged for now.
--
-- The password arrives as a parameter and is hashed with a new random salt (fn_HashPassword). Only the hash
-- and the salt are saved. The password is not stored, not returned, and not written anywhere else.
--
-- Two tabs creating an account with the same email at the same moment:
-- the existence checks read WITH (UPDLOCK, HOLDLOCK). The row does not exist yet, so there is no row to lock;
-- HOLDLOCK locks the empty place in UQ_Users_Email where that email would go (a key-range lock). The second
-- registration waits at its check until the first one commits, then finds the email taken and gets the
-- readable message. Without the hints both would pass the check, and the UNIQUE constraint would stop the
-- second with a raw error 2627. The constraints stay as the last guard.
------------------------------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_RegisterUser
    @Username NVARCHAR(30),
    @Email    NVARCHAR(255),
    @Password NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Salt   BINARY(16) = CRYPT_GEN_RANDOM(16);   -- 16 random bytes, new for every account
    DECLARE @UserID INT;

    SET @Username = TRIM(@Username);
    SET @Email    = TRIM(@Email);

    BEGIN TRY
        BEGIN TRAN;

        -- The same rules as CK_Users_Username and CK_Users_Email, checked first to give a readable message.
        IF @Username IS NULL OR LEN(@Username) < 3 OR @Username LIKE '%[^A-Za-z0-9._]%'
            THROW 50007, 'The username needs 3 to 30 characters: letters, digits, dots or underscores.', 1;

        IF @Email IS NULL OR @Email NOT LIKE '_%@_%._%'
            THROW 50008, 'Enter a valid email address.', 1;

        -- The password rule can only be checked here: the password is never stored, so no constraint sees it.
        IF @Password IS NULL OR LEN(@Password) < 8
           OR @Password NOT LIKE '%[A-Za-z]%'
           OR @Password NOT LIKE '%[0-9]%'
            THROW 50009, 'The password needs at least 8 characters, with at least one letter and one digit.', 1;

        IF EXISTS (SELECT 1 FROM dbo.Users WITH (UPDLOCK, HOLDLOCK) WHERE Email = @Email)
            THROW 50313, 'An account with this email already exists.', 1;

        IF EXISTS (SELECT 1 FROM dbo.Users WITH (UPDLOCK, HOLDLOCK) WHERE Username = @Username)
            THROW 50314, 'This username is taken.', 1;

        -- A new account shows its username as its name.
        INSERT INTO dbo.Users (Name, Username, Email, Role, PasswordHash, PasswordSalt)
        VALUES (@Username, @Username, @Email, 'Visitor', dbo.fn_HashPassword(@Password, @Salt), @Salt);

        SET @UserID = SCOPE_IDENTITY();

        COMMIT;

        -- The new account, so the app can sign it in at once. Never the hash or the salt.
        SELECT UserID, Name, Username, Email, Role
        FROM dbo.Users
        WHERE UserID = @UserID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

------------------------------------------------------------------------------------------------------------
-- sp_ReserveSpot  (Events + Reservations)
-- Rule 3: never overbooked, even when two users reserve the last place at the same moment.
-- Rule 4: one active reservation per user per event, none on a past or cancelled event.
--
-- The first statement reads the event row WITH (UPDLOCK, HOLDLOCK):
--   UPDLOCK   only one transaction at a time can hold it on a row. A second sp_ReserveSpot for the same
--             event waits at this line until the first one commits, then reads the NEW ReservedCount.
--             Without it both would read "1 place left" and both would insert.
--   HOLDLOCK  keeps the lock until COMMIT instead of releasing it after the read.
------------------------------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_ReserveSpot
    @UserID  INT,
    @EventID INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Status        VARCHAR(10);
    DECLARE @StartTime     DATETIME2(0);
    DECLARE @Capacity      INT;
    DECLARE @ReservedCount INT;
    DECLARE @ReservationID INT;

    BEGIN TRY
        BEGIN TRAN;

        SELECT @Status        = Status,
               @StartTime     = StartTime,
               @Capacity      = Capacity,
               @ReservedCount = ReservedCount
        FROM dbo.Events WITH (UPDLOCK, HOLDLOCK)
        WHERE EventID = @EventID;

        IF @Status IS NULL
            THROW 50101, 'Event not found.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.Users WHERE UserID = @UserID)
            THROW 50105, 'User not found.', 1;

        IF @Status = 'Cancelled'
            THROW 50301, 'The event is cancelled.', 1;

        IF @StartTime <= SYSDATETIME()
            THROW 50302, 'The event has already started.', 1;

        IF @ReservedCount >= @Capacity
            THROW 50303, 'The event is full.', 1;

        IF EXISTS (SELECT 1
                   FROM dbo.Reservations
                   WHERE EventID = @EventID
                     AND UserID  = @UserID
                     AND Status  = 'Active')
            THROW 50304, 'You already have a reservation for this event.', 1;

        INSERT INTO dbo.Reservations (EventID, UserID)
        VALUES (@EventID, @UserID);

        SET @ReservationID = SCOPE_IDENTITY();

        UPDATE dbo.Events
        SET ReservedCount = ReservedCount + 1
        WHERE EventID = @EventID;

        COMMIT;

        SELECT @ReservationID AS ReservationID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

------------------------------------------------------------------------------------------------------------
-- sp_CancelReservation  (Reservations + Events)
-- Rule 4: the reservation is not deleted. Its status changes, the date is recorded, the place is freed.
--
-- The event row is locked before anything is changed, the same as in sp_ReserveSpot and sp_CancelEvent.
-- Because all three take the event lock first, they queue one behind the other and cannot deadlock.
------------------------------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_CancelReservation
    @UserID        INT,
    @ReservationID INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @EventID           INT;
    DECLARE @ReservationUserID INT;
    DECLARE @StartTime         DATETIME2(0);

    BEGIN TRY
        BEGIN TRAN;

        SELECT @EventID           = EventID,
               @ReservationUserID = UserID
        FROM dbo.Reservations
        WHERE ReservationID = @ReservationID;

        IF @EventID IS NULL
            THROW 50103, 'Reservation not found.', 1;

        IF @UserID IS NULL OR @UserID <> @ReservationUserID
            THROW 50203, 'This reservation belongs to another user.', 1;

        SELECT @StartTime = StartTime
        FROM dbo.Events WITH (UPDLOCK, HOLDLOCK)
        WHERE EventID = @EventID;

        IF @StartTime <= SYSDATETIME()
            THROW 50302, 'The event has already started.', 1;

        -- "AND Status = 'Active'" makes the check and the change one statement:
        -- if the reservation was cancelled a moment ago, no row is updated.
        UPDATE dbo.Reservations
        SET Status      = 'Cancelled',
            CancelledAt = SYSDATETIME()
        WHERE ReservationID = @ReservationID
          AND Status = 'Active';

        IF @@ROWCOUNT = 0
            THROW 50305, 'The reservation is already cancelled.', 1;

        UPDATE dbo.Events
        SET ReservedCount = ReservedCount - 1
        WHERE EventID = @EventID;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

------------------------------------------------------------------------------------------------------------
-- sp_MarkNotificationsRead
------------------------------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_MarkNotificationsRead
    @UserID INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRAN;

        UPDATE n
        SET n.IsRead = 1
        FROM dbo.Notifications AS n
        JOIN dbo.Reservations  AS r ON r.ReservationID = n.ReservationID
        WHERE r.UserID = @UserID
          AND n.IsRead = 0;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

------------------------------------------------------------------------------------------------------------
-- sp_AddReview  (Reviews + ReviewScores)
-- Rule 7: one review per user per event, only after attending, each aspect scored 1 to 5.
-- The review and its four scores are saved together or not at all.
-- Inserting the scores fires trg_ReviewScores_AvgRating, which updates the venue's rating (rule 9)
-- inside this same transaction.
------------------------------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_AddReview
    @UserID           INT,
    @EventID          INT,
    @Comment          NVARCHAR(1000),
    @AtmosphereScore  INT,
    @PerformanceScore INT,
    @ServiceScore     INT,
    @LocationScore    INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @ReviewID INT;

    -- The four scores as rows, so they can be checked and inserted with one statement each.
    DECLARE @Scores TABLE (AspectName NVARCHAR(100) PRIMARY KEY, Score INT);

    INSERT INTO @Scores (AspectName, Score)
    VALUES ('Atmosphere',  @AtmosphereScore),
           ('Performance', @PerformanceScore),
           ('Service',     @ServiceScore),
           ('Location',    @LocationScore);

    BEGIN TRY
        BEGIN TRAN;

        IF NOT EXISTS (SELECT 1 FROM dbo.Events WHERE EventID = @EventID)
            THROW 50101, 'Event not found.', 1;

        IF EXISTS (SELECT 1 FROM @Scores WHERE Score IS NULL OR Score < 1 OR Score > 5)
            THROW 50005, 'Each score must be between 1 and 5.', 1;

        -- Attended = an active reservation on an event that was not cancelled and has ended.
        IF NOT EXISTS (SELECT 1
                       FROM dbo.Reservations AS r
                       JOIN dbo.Events       AS e ON e.EventID = r.EventID
                       WHERE r.EventID = @EventID
                         AND r.UserID  = @UserID
                         AND r.Status  = 'Active'
                         AND e.Status  = 'Active'
                         AND e.EndTime < SYSDATETIME())
            THROW 50204, 'You can only review an event you attended.', 1;

        IF EXISTS (SELECT 1 FROM dbo.Reviews WHERE EventID = @EventID AND UserID = @UserID)
            THROW 50309, 'You already reviewed this event.', 1;

        INSERT INTO dbo.Reviews (EventID, UserID, Comment)
        VALUES (@EventID, @UserID, @Comment);

        SET @ReviewID = SCOPE_IDENTITY();

        INSERT INTO dbo.ReviewScores (ReviewID, AspectID, Score)
        SELECT @ReviewID, a.AspectID, s.Score
        FROM @Scores AS s
        JOIN dbo.ReviewAspects AS a ON a.Name = s.AspectName;

        COMMIT;

        SELECT @ReviewID AS ReviewID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;

        -- 2627 = duplicate in UQ_Reviews_EventUser. It happens when the same review is sent twice at the
        -- same moment (two tabs): both pass the "already reviewed" check, and the constraint stops the second.
        IF ERROR_NUMBER() = 2627
            THROW 50309, 'You already reviewed this event.', 1;

        THROW;
    END CATCH
END
GO

------------------------------------------------------------------------------------------------------------
-- sp_PayListingFee
-- Rule 8: one payment row; at most one listing fee per venue per month.
-- This is the only owner procedure that does not check the fee, because paying it is the point.
------------------------------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_PayListingFee
    @OwnerID INT,
    @VenueID INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @ListingFee DECIMAL(10,2) = 100.00;
    DECLARE @ThisMonth  DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);

    BEGIN TRY
        BEGIN TRAN;

        EXEC dbo.sp_CheckVenueOwner @OwnerID = @OwnerID, @VenueID = @VenueID;

        IF EXISTS (SELECT 1
                   FROM dbo.Payments
                   WHERE VenueID     = @VenueID
                     AND PaymentType = 'ListingFee'
                     AND PeriodMonth = @ThisMonth)
            THROW 50308, 'The listing fee for this month is already paid.', 1;

        INSERT INTO dbo.Payments (PaymentType, Amount, VenueID, PeriodMonth)
        VALUES ('ListingFee', @ListingFee, @VenueID, @ThisMonth);

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;

        -- 2601 = duplicate in the unique index UQ_Payments_ListingFeeMonth. It happens when the fee is paid
        -- from two tabs at the same moment: both pass the check above, and the index stops the second.
        IF ERROR_NUMBER() = 2601
            THROW 50308, 'The listing fee for this month is already paid.', 1;

        THROW;
    END CATCH
END
GO

------------------------------------------------------------------------------------------------------------
-- sp_PostEvent
-- Rule 1: the event ends after it starts and belongs to an existing venue.
-- Rule 2: only the venue's owner, and only while this month's listing fee is paid.
------------------------------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_PostEvent
    @OwnerID     INT,
    @VenueID     INT,
    @CategoryID  INT,
    @Title       NVARCHAR(150),
    @Description NVARCHAR(1000),
    @StartTime   DATETIME2(0),
    @EndTime     DATETIME2(0),
    @Capacity    INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @EventID INT;

    BEGIN TRY
        BEGIN TRAN;

        EXEC dbo.sp_CheckVenueOwner     @OwnerID = @OwnerID, @VenueID = @VenueID;
        EXEC dbo.sp_CheckListingFeePaid @VenueID = @VenueID;

        IF @Title IS NULL OR TRIM(@Title) = ''
            THROW 50001, 'Title is required.', 1;

        IF @StartTime IS NULL OR @EndTime IS NULL OR @EndTime <= @StartTime
            THROW 50002, 'The event must end after it starts.', 1;

        IF @Capacity IS NULL OR @Capacity <= 0
            THROW 50003, 'Capacity must be greater than zero.', 1;

        IF @StartTime <= SYSDATETIME()
            THROW 50004, 'The event must start in the future.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.Categories WHERE CategoryID = @CategoryID)
            THROW 50106, 'Category not found.', 1;

        INSERT INTO dbo.Events (VenueID, CategoryID, Title, Description, StartTime, EndTime, Capacity)
        VALUES (@VenueID, @CategoryID, TRIM(@Title), @Description, @StartTime, @EndTime, @Capacity);

        SET @EventID = SCOPE_IDENTITY();

        COMMIT;

        SELECT @EventID AS EventID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

------------------------------------------------------------------------------------------------------------
-- sp_UpdateEvent
-- Two owners editing the same event: optimistic concurrency with ROWVERSION.
--
-- Nothing is locked while the owner has the form open. Instead, the form keeps the RowVer it read, and the
-- UPDATE only matches the row if RowVer is still the same. SQL Server changes RowVer on every update of the
-- row, so if anyone changed the event in between (another edit, or even a new reservation changing
-- ReservedCount), the UPDATE matches 0 rows and the owner is asked to reload.
------------------------------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_UpdateEvent
    @OwnerID     INT,
    @EventID     INT,
    @CategoryID  INT,
    @Title       NVARCHAR(150),
    @Description NVARCHAR(1000),
    @StartTime   DATETIME2(0),
    @EndTime     DATETIME2(0),
    @Capacity    INT,
    @RowVer      BINARY(8)      -- the RowVer value the owner's form loaded
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @VenueID          INT;
    DECLARE @Status           VARCHAR(10);
    DECLARE @CurrentStartTime DATETIME2(0);
    DECLARE @ReservedCount    INT;

    BEGIN TRY
        BEGIN TRAN;

        SELECT @VenueID          = VenueID,
               @Status           = Status,
               @CurrentStartTime = StartTime,
               @ReservedCount    = ReservedCount
        FROM dbo.Events
        WHERE EventID = @EventID;

        IF @VenueID IS NULL
            THROW 50101, 'Event not found.', 1;

        EXEC dbo.sp_CheckVenueOwner     @OwnerID = @OwnerID, @VenueID = @VenueID;
        EXEC dbo.sp_CheckListingFeePaid @VenueID = @VenueID;

        IF @Status = 'Cancelled'
            THROW 50301, 'The event is cancelled.', 1;

        IF @CurrentStartTime <= SYSDATETIME()
            THROW 50302, 'The event has already started.', 1;

        IF @Title IS NULL OR TRIM(@Title) = ''
            THROW 50001, 'Title is required.', 1;

        IF @StartTime IS NULL OR @EndTime IS NULL OR @EndTime <= @StartTime
            THROW 50002, 'The event must end after it starts.', 1;

        IF @Capacity IS NULL OR @Capacity <= 0
            THROW 50003, 'Capacity must be greater than zero.', 1;

        IF @StartTime <= SYSDATETIME()
            THROW 50004, 'The event must start in the future.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.Categories WHERE CategoryID = @CategoryID)
            THROW 50106, 'Category not found.', 1;

        IF @Capacity < @ReservedCount
            THROW 50310, 'Capacity cannot be lower than the number of reservations.', 1;

        -- Rule 6 again: moving the event must not put one of its performers on two events at once.
        IF EXISTS (SELECT 1
                   FROM dbo.EventPerformers AS mine
                   JOIN dbo.EventPerformers AS other      ON other.PerformerID = mine.PerformerID
                                                         AND other.EventID    <> mine.EventID
                   JOIN dbo.Events          AS otherEvent ON otherEvent.EventID = other.EventID
                   WHERE mine.EventID      = @EventID
                     AND otherEvent.Status = 'Active'
                     AND @StartTime           < otherEvent.EndTime
                     AND otherEvent.StartTime < @EndTime)
            THROW 50307, 'A performer booked on this event is busy at the new time.', 1;

        UPDATE dbo.Events
        SET CategoryID  = @CategoryID,
            Title       = TRIM(@Title),
            Description = @Description,
            StartTime   = @StartTime,
            EndTime     = @EndTime,
            Capacity    = @Capacity
        WHERE EventID = @EventID
          AND RowVer  = @RowVer;

        IF @@ROWCOUNT = 0
            THROW 50306, 'The event was changed by someone else. Reload it and try again.', 1;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

------------------------------------------------------------------------------------------------------------
-- sp_FeatureEvent  (Payments + Events)
-- The payment and the FeaturedUntil date are saved together: never a paid event that is not featured,
-- never a featured event that was not paid.
------------------------------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_FeatureEvent
    @OwnerID INT,
    @EventID INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @FeaturedFee   DECIMAL(10,2) = 25.00;
    DECLARE @VenueID       INT;
    DECLARE @Status        VARCHAR(10);
    DECLARE @StartTime     DATETIME2(0);
    DECLARE @EndTime       DATETIME2(0);
    DECLARE @FeaturedUntil DATETIME2(0);

    BEGIN TRY
        BEGIN TRAN;

        -- Locked so that featuring the same event from two tabs cannot charge the venue twice.
        SELECT @VenueID       = VenueID,
               @Status        = Status,
               @StartTime     = StartTime,
               @EndTime       = EndTime,
               @FeaturedUntil = FeaturedUntil
        FROM dbo.Events WITH (UPDLOCK, HOLDLOCK)
        WHERE EventID = @EventID;

        IF @VenueID IS NULL
            THROW 50101, 'Event not found.', 1;

        EXEC dbo.sp_CheckVenueOwner     @OwnerID = @OwnerID, @VenueID = @VenueID;
        EXEC dbo.sp_CheckListingFeePaid @VenueID = @VenueID;

        IF @Status = 'Cancelled'
            THROW 50301, 'The event is cancelled.', 1;

        IF @StartTime <= SYSDATETIME()
            THROW 50302, 'The event has already started.', 1;

        IF @FeaturedUntil IS NOT NULL
            THROW 50312, 'The event is already featured.', 1;

        INSERT INTO dbo.Payments (PaymentType, Amount, VenueID, EventID)
        VALUES ('FeaturedEvent', @FeaturedFee, @VenueID, @EventID);

        -- Featured until the event is over.
        UPDATE dbo.Events
        SET FeaturedUntil = @EndTime
        WHERE EventID = @EventID;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

------------------------------------------------------------------------------------------------------------
-- sp_CancelEvent  (Events + Reservations + Notifications)
-- Rule 5: cancelling an event cancels all its active reservations and notifies each user, all or nothing.
--
-- If any step fails (say, step 4), the CATCH rolls back steps 2 and 3 as well: the event is still active,
-- no notification exists, no reservation changed.
--
-- A reservation arriving during the cancel: sp_ReserveSpot also starts by locking the event row, so it
-- either finishes before step 1 (and its reservation is cancelled and notified here), or waits until the
-- COMMIT and then sees a cancelled event. It can never slip in between.
------------------------------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_CancelEvent
    @OwnerID INT,
    @EventID INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @VenueID   INT;
    DECLARE @Status    VARCHAR(10);
    DECLARE @StartTime DATETIME2(0);
    DECLARE @Title     NVARCHAR(150);
    DECLARE @Now       DATETIME2(0) = SYSDATETIME();

    BEGIN TRY
        BEGIN TRAN;

        -- Step 1: lock the event row and check that the caller may cancel it.
        SELECT @VenueID   = VenueID,
               @Status    = Status,
               @StartTime = StartTime,
               @Title     = Title
        FROM dbo.Events WITH (UPDLOCK, HOLDLOCK)
        WHERE EventID = @EventID;

        IF @VenueID IS NULL
            THROW 50101, 'Event not found.', 1;

        EXEC dbo.sp_CheckVenueOwner     @OwnerID = @OwnerID, @VenueID = @VenueID;
        EXEC dbo.sp_CheckListingFeePaid @VenueID = @VenueID;

        IF @Status = 'Cancelled'
            THROW 50301, 'The event is cancelled.', 1;

        IF @StartTime <= @Now
            THROW 50302, 'The event has already started.', 1;

        -- Step 2: cancel the event.
        UPDATE dbo.Events
        SET Status      = 'Cancelled',
            CancelledAt = @Now
        WHERE EventID = @EventID;

        -- Step 3: one notification per active reservation, in a single statement (no loop).
        -- This runs before step 4 because it selects the reservations that are still Active.
        INSERT INTO dbo.Notifications (ReservationID, Message, CreatedAt)
        SELECT r.ReservationID,
               'The event "' + @Title + '" was cancelled by the venue.',
               @Now
        FROM dbo.Reservations AS r
        WHERE r.EventID = @EventID
          AND r.Status  = 'Active';

        -- Step 4: cancel those reservations and free all the places.
        UPDATE dbo.Reservations
        SET Status      = 'Cancelled',
            CancelledAt = @Now
        WHERE EventID = @EventID
          AND Status  = 'Active';

        UPDATE dbo.Events
        SET ReservedCount = 0
        WHERE EventID = @EventID;

        -- Step 5: make all of it permanent at once.
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

------------------------------------------------------------------------------------------------------------
-- sp_BookPerformer  (EventPerformers + Payments)
-- The booking and its hosting-fee payment are saved together or not at all.
-- Rule 6 (no overlapping bookings) is enforced by trg_EventPerformers_NoOverlap when the row is inserted;
-- its THROW lands in the CATCH below and the whole booking is rolled back.
------------------------------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_BookPerformer
    @OwnerID     INT,
    @EventID     INT,
    @PerformerID INT,
    @HostingFee  DECIMAL(10,2)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @VenueID       INT;
    DECLARE @Status        VARCHAR(10);
    DECLARE @StartTime     DATETIME2(0);
    DECLARE @PerformerName NVARCHAR(150);

    BEGIN TRY
        BEGIN TRAN;

        SELECT @VenueID   = VenueID,
               @Status    = Status,
               @StartTime = StartTime
        FROM dbo.Events WITH (UPDLOCK, HOLDLOCK)
        WHERE EventID = @EventID;

        IF @VenueID IS NULL
            THROW 50101, 'Event not found.', 1;

        EXEC dbo.sp_CheckVenueOwner     @OwnerID = @OwnerID, @VenueID = @VenueID;
        EXEC dbo.sp_CheckListingFeePaid @VenueID = @VenueID;

        IF @Status = 'Cancelled'
            THROW 50301, 'The event is cancelled.', 1;

        IF @StartTime <= SYSDATETIME()
            THROW 50302, 'The event has already started.', 1;

        IF @HostingFee IS NULL OR @HostingFee < 0
            THROW 50006, 'The hosting fee cannot be negative.', 1;

        -- Locking the performer row makes two owners who book the same performer at the same moment
        -- go one after the other, so the second one's overlap check sees the first one's booking.
        SELECT @PerformerName = Name
        FROM dbo.Performers WITH (UPDLOCK, HOLDLOCK)
        WHERE PerformerID = @PerformerID;

        IF @PerformerName IS NULL
            THROW 50104, 'Performer not found.', 1;

        IF EXISTS (SELECT 1
                   FROM dbo.EventPerformers
                   WHERE EventID     = @EventID
                     AND PerformerID = @PerformerID)
            THROW 50311, 'The performer is already booked on this event.', 1;

        INSERT INTO dbo.EventPerformers (EventID, PerformerID, HostingFee)
        VALUES (@EventID, @PerformerID, @HostingFee);

        -- A free booking has nothing to pay, and Payments does not accept an amount of zero.
        IF @HostingFee > 0
            INSERT INTO dbo.Payments (PaymentType, Amount, VenueID, EventID, PerformerID)
            VALUES ('HostingFee', @HostingFee, @VenueID, @EventID, @PerformerID);

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

PRINT '05_procedures_write.sql: 11 procedures created.';
GO
