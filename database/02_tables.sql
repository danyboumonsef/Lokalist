-- 02_tables.sql
-- The 14 tables with their keys and constraints.
--
-- WARNING: this script drops and recreates every table, so all data is lost.
-- The triggers, indexes and full-text indexes go with the tables, so run scripts 03 to 08 again afterwards
-- (or run run_all.sql, which does everything in order).

USE EventDiscovery;
GO

-- Filtered indexes only work when these two options are ON.
-- SSMS turns them on by default; sqlcmd does not, so every script sets them.
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- Child tables first, so no foreign key blocks a drop.
DROP TABLE IF EXISTS
    dbo.Payments,
    dbo.ReviewScores,
    dbo.Reviews,
    dbo.Notifications,
    dbo.Reservations,
    dbo.EventPerformers,
    dbo.Events,
    dbo.Performers,
    dbo.Venues,
    dbo.Users,
    dbo.ReviewAspects,
    dbo.PerformanceTypes,
    dbo.Categories,
    dbo.Areas;
GO

------------------------------------------------------------------------------------------------------------
-- Lookup tables
------------------------------------------------------------------------------------------------------------

CREATE TABLE dbo.Areas
(
    AreaID INT IDENTITY(1,1) NOT NULL,
    Name   NVARCHAR(100)     NOT NULL,

    CONSTRAINT PK_Areas      PRIMARY KEY (AreaID),
    CONSTRAINT UQ_Areas_Name UNIQUE (Name)
);

CREATE TABLE dbo.Categories
(
    CategoryID INT IDENTITY(1,1) NOT NULL,
    Name       NVARCHAR(100)     NOT NULL,

    CONSTRAINT PK_Categories      PRIMARY KEY (CategoryID),
    CONSTRAINT UQ_Categories_Name UNIQUE (Name)
);

CREATE TABLE dbo.PerformanceTypes
(
    PerformanceTypeID INT IDENTITY(1,1) NOT NULL,
    Name              NVARCHAR(100)     NOT NULL,

    CONSTRAINT PK_PerformanceTypes      PRIMARY KEY (PerformanceTypeID),
    CONSTRAINT UQ_PerformanceTypes_Name UNIQUE (Name)
);

-- AppliesTo says what the aspect scores: the event itself, or the venue that hosted it.
-- Only the 'Venue' aspects count towards Venues.AvgRating.
CREATE TABLE dbo.ReviewAspects
(
    AspectID  INT IDENTITY(1,1) NOT NULL,
    Name      NVARCHAR(100)     NOT NULL,
    AppliesTo VARCHAR(10)       NOT NULL,

    CONSTRAINT PK_ReviewAspects           PRIMARY KEY (AspectID),
    CONSTRAINT UQ_ReviewAspects_Name      UNIQUE (Name),
    CONSTRAINT CK_ReviewAspects_AppliesTo CHECK (AppliesTo IN ('Event', 'Venue'))
);
GO

------------------------------------------------------------------------------------------------------------
-- People and places
------------------------------------------------------------------------------------------------------------

-- Name is what the pages show. Username is the unique handle a visitor picks when creating an account
-- (a new account shows its username as its name).
--
-- The password itself is never stored. sp_RegisterUser stores:
--   PasswordSalt  16 random bytes, different for every account
--   PasswordHash  fn_HashPassword(password, salt): 64 bytes that cannot be turned back into the password
-- Both are NULL for an account with no password: the generated demo accounts, and the business and admin
-- accounts, which still sign in by email only. An account that has a password can only be entered with it.
--
-- The collation is case-insensitive, so the UNIQUE constraints also stop "Alex" next to "alex".
CREATE TABLE dbo.Users
(
    UserID       INT IDENTITY(1,1) NOT NULL,
    Name         NVARCHAR(100)     NOT NULL,
    Username     NVARCHAR(30)      NOT NULL,
    Email        NVARCHAR(255)     NOT NULL,
    Role         VARCHAR(10)       NOT NULL CONSTRAINT DF_Users_Role DEFAULT ('Visitor'),
    PasswordHash BINARY(64)        NULL,
    PasswordSalt BINARY(16)        NULL,

    CONSTRAINT PK_Users          PRIMARY KEY (UserID),
    CONSTRAINT UQ_Users_Email    UNIQUE (Email),
    CONSTRAINT UQ_Users_Username UNIQUE (Username),
    CONSTRAINT CK_Users_Role     CHECK (Role IN ('Visitor', 'Owner', 'Admin')),
    -- Something, then @, then something, a dot and something: catches typos, not every invalid address.
    CONSTRAINT CK_Users_Email    CHECK (Email LIKE '_%@_%._%'),
    -- 3 to 30 characters, only letters, digits, dot and underscore. [^...] means "any character NOT in the list",
    -- so the second test is "there is no forbidden character".
    CONSTRAINT CK_Users_Username CHECK (LEN(Username) >= 3 AND Username NOT LIKE '%[^A-Za-z0-9._]%'),
    -- A hash without its salt could never be checked, and a salt alone means nothing: both or neither.
    CONSTRAINT CK_Users_Password CHECK (
           (PasswordHash IS NULL     AND PasswordSalt IS NULL)
        OR (PasswordHash IS NOT NULL AND PasswordSalt IS NOT NULL))
);

-- AvgRating is NULL until the venue has its first review. The trigger on ReviewScores keeps it up to date.
CREATE TABLE dbo.Venues
(
    VenueID   INT IDENTITY(1,1) NOT NULL,
    OwnerID   INT               NOT NULL,
    AreaID    INT               NOT NULL,
    Name      NVARCHAR(150)     NOT NULL,
    Address   NVARCHAR(250)     NOT NULL,
    AvgRating DECIMAL(3,2)      NULL,

    CONSTRAINT PK_Venues           PRIMARY KEY (VenueID),
    CONSTRAINT FK_Venues_Users     FOREIGN KEY (OwnerID) REFERENCES dbo.Users (UserID),
    CONSTRAINT FK_Venues_Areas     FOREIGN KEY (AreaID)  REFERENCES dbo.Areas (AreaID),
    CONSTRAINT CK_Venues_AvgRating CHECK (AvgRating BETWEEN 1 AND 5)
);

CREATE TABLE dbo.Performers
(
    PerformerID       INT IDENTITY(1,1) NOT NULL,
    Name              NVARCHAR(150)     NOT NULL,
    PerformanceTypeID INT               NOT NULL,
    Phone             VARCHAR(30)       NULL,

    CONSTRAINT PK_Performers                  PRIMARY KEY (PerformerID),
    CONSTRAINT FK_Performers_PerformanceTypes FOREIGN KEY (PerformanceTypeID)
        REFERENCES dbo.PerformanceTypes (PerformanceTypeID)
);
GO

------------------------------------------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------------------------------------------

-- No AreaID here: the area belongs to the venue (3NF), so it is read through the join.
-- ReservedCount is the number of active reservations. It is stored so that "is the event full?" is one row
-- read, and CK_Events_ReservedCount makes overbooking impossible even if a procedure had a bug.
-- RowVer changes by itself on every update of the row; sp_UpdateEvent uses it to detect a stale edit.
CREATE TABLE dbo.Events
(
    EventID       INT IDENTITY(1,1) NOT NULL,
    VenueID       INT               NOT NULL,
    CategoryID    INT               NOT NULL,
    Title         NVARCHAR(150)     NOT NULL,
    Description   NVARCHAR(1000)    NULL,
    StartTime     DATETIME2(0)      NOT NULL,
    EndTime       DATETIME2(0)      NOT NULL,
    Capacity      INT               NOT NULL,
    ReservedCount INT               NOT NULL CONSTRAINT DF_Events_ReservedCount DEFAULT (0),
    Status        VARCHAR(10)       NOT NULL CONSTRAINT DF_Events_Status DEFAULT ('Active'),
    CancelledAt   DATETIME2(0)      NULL,
    FeaturedUntil DATETIME2(0)      NULL,
    RowVer        ROWVERSION        NOT NULL,

    CONSTRAINT PK_Events               PRIMARY KEY (EventID),
    CONSTRAINT FK_Events_Venues        FOREIGN KEY (VenueID)    REFERENCES dbo.Venues (VenueID),
    CONSTRAINT FK_Events_Categories    FOREIGN KEY (CategoryID) REFERENCES dbo.Categories (CategoryID),
    CONSTRAINT CK_Events_TitleNotBlank CHECK (LEN(Title) > 0),
    CONSTRAINT CK_Events_EndAfterStart CHECK (EndTime > StartTime),
    CONSTRAINT CK_Events_Capacity      CHECK (Capacity > 0),
    CONSTRAINT CK_Events_ReservedCount CHECK (ReservedCount BETWEEN 0 AND Capacity),
    CONSTRAINT CK_Events_Status        CHECK (Status IN ('Active', 'Cancelled')),
    -- A cancelled event has a cancellation date, and an active one does not.
    CONSTRAINT CK_Events_CancelledAt   CHECK (
           (Status = 'Cancelled' AND CancelledAt IS NOT NULL)
        OR (Status = 'Active'    AND CancelledAt IS NULL))
);

-- Many-to-many between Events and Performers. HostingFee is the fee agreed for this booking;
-- the Payments row records when it was paid.
CREATE TABLE dbo.EventPerformers
(
    EventID     INT           NOT NULL,
    PerformerID INT           NOT NULL,
    HostingFee  DECIMAL(10,2) NOT NULL,

    CONSTRAINT PK_EventPerformers            PRIMARY KEY (EventID, PerformerID),
    CONSTRAINT FK_EventPerformers_Events     FOREIGN KEY (EventID)     REFERENCES dbo.Events (EventID),
    CONSTRAINT FK_EventPerformers_Performers FOREIGN KEY (PerformerID) REFERENCES dbo.Performers (PerformerID),
    CONSTRAINT CK_EventPerformers_HostingFee CHECK (HostingFee >= 0)
);
GO

------------------------------------------------------------------------------------------------------------
-- Reservations (the large table) and notifications
------------------------------------------------------------------------------------------------------------

-- A reservation is never deleted. Cancelling it changes Status and fills CancelledAt.
CREATE TABLE dbo.Reservations
(
    ReservationID INT IDENTITY(1,1) NOT NULL,
    EventID       INT               NOT NULL,
    UserID        INT               NOT NULL,
    Status        VARCHAR(10)       NOT NULL CONSTRAINT DF_Reservations_Status DEFAULT ('Active'),
    CreatedAt     DATETIME2(0)      NOT NULL CONSTRAINT DF_Reservations_CreatedAt DEFAULT (SYSDATETIME()),
    CancelledAt   DATETIME2(0)      NULL,

    CONSTRAINT PK_Reservations             PRIMARY KEY (ReservationID),
    CONSTRAINT FK_Reservations_Events      FOREIGN KEY (EventID) REFERENCES dbo.Events (EventID),
    CONSTRAINT FK_Reservations_Users       FOREIGN KEY (UserID)  REFERENCES dbo.Users (UserID),
    CONSTRAINT CK_Reservations_Status      CHECK (Status IN ('Active', 'Cancelled')),
    CONSTRAINT CK_Reservations_CancelledAt CHECK (
           (Status = 'Cancelled' AND CancelledAt IS NOT NULL)
        OR (Status = 'Active'    AND CancelledAt IS NULL))
);

-- At most one ACTIVE reservation per user per event. The WHERE makes the rule ignore cancelled rows,
-- so a user who cancelled can reserve again and the old row stays as history.
-- A plain UNIQUE constraint cannot have a WHERE, which is why this is a filtered unique index.
CREATE UNIQUE INDEX UQ_Reservations_ActiveUserEvent
    ON dbo.Reservations (EventID, UserID)
    WHERE Status = 'Active';

-- The user and the event are not repeated here: they are reached through the reservation.
CREATE TABLE dbo.Notifications
(
    NotificationID INT IDENTITY(1,1) NOT NULL,
    ReservationID  INT               NOT NULL,
    Message        NVARCHAR(300)     NOT NULL,
    CreatedAt      DATETIME2(0)      NOT NULL CONSTRAINT DF_Notifications_CreatedAt DEFAULT (SYSDATETIME()),
    IsRead         BIT               NOT NULL CONSTRAINT DF_Notifications_IsRead DEFAULT (0),

    CONSTRAINT PK_Notifications              PRIMARY KEY (NotificationID),
    CONSTRAINT FK_Notifications_Reservations FOREIGN KEY (ReservationID)
        REFERENCES dbo.Reservations (ReservationID)
);
GO

------------------------------------------------------------------------------------------------------------
-- Reviews
------------------------------------------------------------------------------------------------------------

CREATE TABLE dbo.Reviews
(
    ReviewID  INT IDENTITY(1,1) NOT NULL,
    EventID   INT               NOT NULL,
    UserID    INT               NOT NULL,
    Comment   NVARCHAR(1000)    NULL,
    CreatedAt DATETIME2(0)      NOT NULL CONSTRAINT DF_Reviews_CreatedAt DEFAULT (SYSDATETIME()),

    CONSTRAINT PK_Reviews           PRIMARY KEY (ReviewID),
    CONSTRAINT FK_Reviews_Events    FOREIGN KEY (EventID) REFERENCES dbo.Events (EventID),
    CONSTRAINT FK_Reviews_Users     FOREIGN KEY (UserID)  REFERENCES dbo.Users (UserID),
    -- One review per user per event
    CONSTRAINT UQ_Reviews_EventUser UNIQUE (EventID, UserID)
);

-- One row per aspect of a review. The composite key means an aspect is scored once per review.
CREATE TABLE dbo.ReviewScores
(
    ReviewID INT     NOT NULL,
    AspectID INT     NOT NULL,
    Score    TINYINT NOT NULL,

    CONSTRAINT PK_ReviewScores               PRIMARY KEY (ReviewID, AspectID),
    CONSTRAINT FK_ReviewScores_Reviews       FOREIGN KEY (ReviewID) REFERENCES dbo.Reviews (ReviewID),
    CONSTRAINT FK_ReviewScores_ReviewAspects FOREIGN KEY (AspectID) REFERENCES dbo.ReviewAspects (AspectID),
    CONSTRAINT CK_ReviewScores_Score         CHECK (Score BETWEEN 1 AND 5)
);
GO

------------------------------------------------------------------------------------------------------------
-- Payments: one row per payment
------------------------------------------------------------------------------------------------------------

-- Which columns are filled depends on the payment type:
--   ListingFee     the venue pays the platform for one month   -> PeriodMonth (first day of that month)
--   FeaturedEvent  the venue pays to list an event first       -> EventID
--   HostingFee     a performer pays the venue for one booking  -> EventID + PerformerID
CREATE TABLE dbo.Payments
(
    PaymentID   INT IDENTITY(1,1) NOT NULL,
    PaymentType VARCHAR(20)       NOT NULL,
    Amount      DECIMAL(10,2)     NOT NULL,
    PaidAt      DATETIME2(0)      NOT NULL CONSTRAINT DF_Payments_PaidAt DEFAULT (SYSDATETIME()),
    VenueID     INT               NOT NULL,
    EventID     INT               NULL,
    PerformerID INT               NULL,
    PeriodMonth DATE              NULL,

    CONSTRAINT PK_Payments        PRIMARY KEY (PaymentID),
    CONSTRAINT FK_Payments_Venues FOREIGN KEY (VenueID) REFERENCES dbo.Venues (VenueID),
    CONSTRAINT FK_Payments_Events FOREIGN KEY (EventID) REFERENCES dbo.Events (EventID),
    -- A hosting fee must point at a real booking, not just at an event and a performer that both exist.
    CONSTRAINT FK_Payments_EventPerformers FOREIGN KEY (EventID, PerformerID)
        REFERENCES dbo.EventPerformers (EventID, PerformerID),
    CONSTRAINT CK_Payments_PaymentType CHECK (PaymentType IN ('ListingFee', 'FeaturedEvent', 'HostingFee')),
    CONSTRAINT CK_Payments_Amount      CHECK (Amount > 0),
    CONSTRAINT CK_Payments_TypeColumns CHECK (
           (PaymentType = 'ListingFee'    AND PeriodMonth IS NOT NULL AND EventID IS NULL     AND PerformerID IS NULL)
        OR (PaymentType = 'FeaturedEvent' AND PeriodMonth IS NULL     AND EventID IS NOT NULL AND PerformerID IS NULL)
        OR (PaymentType = 'HostingFee'    AND PeriodMonth IS NULL     AND EventID IS NOT NULL AND PerformerID IS NOT NULL)),
    -- PeriodMonth is always the first day of the month, so "November 2026" has exactly one value.
    CONSTRAINT CK_Payments_PeriodMonth CHECK (PeriodMonth IS NULL OR DAY(PeriodMonth) = 1)
);

-- A venue pays the listing fee at most once per month. Filtered, because the rule is only about listing fees.
CREATE UNIQUE INDEX UQ_Payments_ListingFeeMonth
    ON dbo.Payments (VenueID, PeriodMonth)
    WHERE PaymentType = 'ListingFee';
GO

PRINT '02_tables.sql: 14 tables created.';
GO
