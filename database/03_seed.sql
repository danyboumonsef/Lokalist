-- 03_seed.sql
-- Generates all the data: 20,000 users, 200 venues, 2,000 events, 300,000 reservations and the rest.
-- Run it on empty tables (straight after 02_tables.sql). It takes a few seconds.
--
-- How the data is laid out, so the numbers are easy to check:
--   * User 1 is the admin, users 2 to 101 are the 100 owners, users 102 to 20,000 are the 19,899 visitors.
--   * Each owner has 2 venues. Each venue has 10 events: 6 in the past, 1 today, 3 in the next 3 days.
--   * Each event has 150 reservations ("seats" 1 to 150), given to 150 different visitors.
--   * All dates are counted from the day the script runs, so "today" always has 200 events.
--     Run 02 and 03 again on another day to move the data to that day.
--
-- Two tools used throughout:
--   GENERATE_SERIES(1, N)  returns the numbers 1 to N as rows (column name: value). It replaces a loop.
--   x % N                  the remainder of x / N, used to cycle through N choices (0 to N-1).

USE EventDiscovery;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;   -- any error cancels the whole seed, so the tables are never left half filled

IF EXISTS (SELECT 1 FROM dbo.Users)
    THROW 50000, 'The tables already contain data. Run 02_tables.sql first, then this script.', 1;

DECLARE @Now      DATETIME2(0) = SYSDATETIME();
DECLARE @Midnight DATETIME2(0) = CAST(CAST(@Now AS DATE) AS DATETIME2(0));   -- today at 00:00
DECLARE @ThisMonth DATE        = DATEFROMPARTS(YEAR(@Now), MONTH(@Now), 1);  -- first day of this month

DECLARE @UserCount      INT = 20000;
DECLARE @OwnerCount     INT = 100;
DECLARE @FirstVisitorID INT = 102;      -- 1 admin + 100 owners come before
DECLARE @VisitorCount   INT = 19899;    -- 20,000 - 101
DECLARE @VenueCount     INT = 200;
DECLARE @PerformerCount INT = 500;
DECLARE @SeatsPerEvent  INT = 150;

BEGIN TRAN;

------------------------------------------------------------------------------------------------------------
-- 1. Lookup tables
------------------------------------------------------------------------------------------------------------

INSERT INTO dbo.Areas (Name)
VALUES ('Jounieh'), ('Kaslik'), ('Byblos'), ('Batroun'), ('Hamra'), ('Achrafieh'), ('Gemmayzeh'),
       ('Mar Mikhael'), ('Badaro'), ('Verdun'), ('Dbayeh'), ('Zalka'), ('Antelias'), ('Jal el Dib'),
       ('Broummana'), ('Beit Mery'), ('Faraya'), ('Zahle'), ('Tripoli'), ('Saida'), ('Tyre'), ('Ehden'),
       ('Zouk Mosbeh'), ('Zouk Mikael'), ('Adma'), ('Ajaltoun'), ('Baabda'), ('Hazmieh'), ('Sin el Fil'),
       ('Mansourieh');

INSERT INTO dbo.Categories (Name)
VALUES ('Trivia Night'), ('Live Music'), ('Karaoke'), ('Stand-up Comedy'), ('DJ Night'),
       ('Themed Night'), ('Happy Hour'), ('Open Mic'), ('Board Games'), ('Sports Screening');

INSERT INTO dbo.PerformanceTypes (Name)
VALUES ('Singer'), ('DJ'), ('Magician'), ('Comedian'), ('Band'), ('Dancer'), ('Pianist'), ('Host');

INSERT INTO dbo.ReviewAspects (Name, AppliesTo)
VALUES ('Atmosphere', 'Event'), ('Performance', 'Event'), ('Service', 'Venue'), ('Location', 'Venue');

------------------------------------------------------------------------------------------------------------
-- 2. Word lists used to build names. Number is the position in the list, starting at 0.
------------------------------------------------------------------------------------------------------------

DECLARE @FirstNames TABLE (Number INT PRIMARY KEY, FirstName NVARCHAR(50));
INSERT INTO @FirstNames (Number, FirstName)
VALUES (0, 'Adam'), (1, 'Maya'), (2, 'Karim'), (3, 'Lea'), (4, 'Elie'), (5, 'Nour'), (6, 'Georges'),
       (7, 'Rita'), (8, 'Charbel'), (9, 'Yara'), (10, 'Tony'), (11, 'Sara'), (12, 'Rami'), (13, 'Lynn'),
       (14, 'Marc'), (15, 'Jana'), (16, 'Fadi'), (17, 'Tia'), (18, 'Joe'), (19, 'Carla'), (20, 'Ziad'),
       (21, 'Mira'), (22, 'Paul'), (23, 'Hala'), (24, 'Sami');

DECLARE @LastNames TABLE (Number INT PRIMARY KEY, LastName NVARCHAR(50));
INSERT INTO @LastNames (Number, LastName)
VALUES (0, 'Khoury'), (1, 'Haddad'), (2, 'Saad'), (3, 'Nassar'), (4, 'Karam'), (5, 'Daher'), (6, 'Farah'),
       (7, 'Hanna'), (8, 'Maalouf'), (9, 'Rahme'), (10, 'Tannous'), (11, 'Abboud'), (12, 'Chidiac'),
       (13, 'Younes'), (14, 'Azar'), (15, 'Saliba'), (16, 'Mansour'), (17, 'Nader'), (18, 'Sfeir'),
       (19, 'Tabet');

DECLARE @VenueFirstWords TABLE (Number INT PRIMARY KEY, Word NVARCHAR(50));
INSERT INTO @VenueFirstWords (Number, Word)
VALUES (0, 'Blue'), (1, 'Golden'), (2, 'Rusty'), (3, 'Velvet'), (4, 'Cedar'), (5, 'Copper'), (6, 'Lazy'),
       (7, 'Midnight'), (8, 'Old'), (9, 'Urban'), (10, 'Hidden'), (11, 'Electric'), (12, 'Salty'),
       (13, 'Wild'), (14, 'Sunny'), (15, 'Lucky'), (16, 'Silver'), (17, 'Crimson'), (18, 'Noble'),
       (19, 'Cozy');

DECLARE @VenueSecondWords TABLE (Number INT PRIMARY KEY, Word NVARCHAR(50));
INSERT INTO @VenueSecondWords (Number, Word)
VALUES (0, 'Lantern'), (1, 'Anchor'), (2, 'Barrel'), (3, 'Owl'), (4, 'Terrace'), (5, 'Garden'),
       (6, 'Corner'), (7, 'Rooftop'), (8, 'Cellar'), (9, 'Stage');

------------------------------------------------------------------------------------------------------------
-- 3. Users: 20,000
--    25 first names x 20 last names = 500 different names, repeated. The email is what makes a user unique.
--    The username is the part of the email before the @ (admin, owner1, visitor1...).
--    No generated account has a password: they sign in with "sign in as" (email only), as before.
------------------------------------------------------------------------------------------------------------

INSERT INTO dbo.Users (Name, Username, Email, Role)
SELECT
    f.FirstName + ' ' + l.LastName,
    CASE
        WHEN n.value = 1               THEN 'admin'
        WHEN n.value <= 1 + @OwnerCount THEN 'owner'   + CAST(n.value - 1 AS VARCHAR(10))
        ELSE                                'visitor' + CAST(n.value - 1 - @OwnerCount AS VARCHAR(10))
    END,
    CASE
        WHEN n.value = 1               THEN 'admin@example.com'
        WHEN n.value <= 1 + @OwnerCount THEN 'owner'   + CAST(n.value - 1 AS VARCHAR(10)) + '@example.com'
        ELSE                                'visitor' + CAST(n.value - 1 - @OwnerCount AS VARCHAR(10)) + '@example.com'
    END,
    CASE
        WHEN n.value = 1               THEN 'Admin'
        WHEN n.value <= 1 + @OwnerCount THEN 'Owner'
        ELSE                                'Visitor'
    END
FROM GENERATE_SERIES(1, @UserCount) AS n
JOIN @FirstNames AS f ON f.Number = (n.value - 1) % 25
JOIN @LastNames  AS l ON l.Number = ((n.value - 1) / 25) % 20
ORDER BY n.value;   -- so UserID follows the number: 1 = admin, 2-101 = owners, 102+ = visitors

------------------------------------------------------------------------------------------------------------
-- 4. Venues: 200, two per owner
--    The area is random. RAND() would give every row the same number, because it runs once per statement.
--    NEWID() runs once per row; CHECKSUM turns it into an integer and % 30 brings it into 0-29.
------------------------------------------------------------------------------------------------------------

INSERT INTO dbo.Venues (OwnerID, AreaID, Name, Address)
SELECT
    2 + (n.value - 1) % @OwnerCount,                      -- owners are users 2 to 101
    1 + ABS(CHECKSUM(NEWID())) % 30,
    'The ' + w1.Word + ' ' + w2.Word,
    CAST(n.value AS VARCHAR(10)) + ' Main Street'
FROM GENERATE_SERIES(1, @VenueCount) AS n
JOIN @VenueFirstWords  AS w1 ON w1.Number = (n.value - 1) % 20
JOIN @VenueSecondWords AS w2 ON w2.Number = ((n.value - 1) / 20) % 10
ORDER BY n.value;

------------------------------------------------------------------------------------------------------------
-- 5. Performers: 500, each with a different name
------------------------------------------------------------------------------------------------------------

INSERT INTO dbo.Performers (Name, PerformanceTypeID, Phone)
SELECT
    f.FirstName + ' ' + l.LastName,
    1 + (n.value - 1) % 8,
    '+961 3 ' + CAST(100000 + n.value AS VARCHAR(10))
FROM GENERATE_SERIES(1, @PerformerCount) AS n
JOIN @FirstNames AS f ON f.Number = (n.value - 1) % 25
JOIN @LastNames  AS l ON l.Number = ((n.value - 1) / 25) % 20
ORDER BY n.value;

------------------------------------------------------------------------------------------------------------
-- 6. Events: 2,000 = 200 venues x 10 slots
--    A slot is one of the venue's 10 events. DayOffset is its day, counted from today.
------------------------------------------------------------------------------------------------------------

DECLARE @Slots TABLE (Slot INT PRIMARY KEY, DayOffset INT);
INSERT INTO @Slots (Slot, DayOffset)
VALUES (0, -30), (1, -21), (2, -14), (3, -7), (4, -3), (5, -1),   -- past
       (6, 0),                                                    -- today
       (7, 1), (8, 2), (9, 3);                                    -- upcoming

-- Two titles per category, so the search has different words to find.
DECLARE @EventTexts TABLE (CategoryName NVARCHAR(100), Variant INT, Title NVARCHAR(100), Description NVARCHAR(300));
INSERT INTO @EventTexts (CategoryName, Variant, Title, Description)
VALUES
('Trivia Night',     0, 'General Knowledge Trivia',        'Teams of up to six answer five rounds of general knowledge questions. Prizes for the top three teams.'),
('Trivia Night',     1, 'Movie and Series Trivia',         'Quotes, soundtracks and scenes from films and series. Bring a team or join one at the door.'),
('Live Music',       0, 'Acoustic Live Session',           'An evening of acoustic covers and original songs played live.'),
('Live Music',       1, 'Jazz and Blues Evening',          'A live band plays jazz standards and blues classics all night.'),
('Karaoke',          0, 'Karaoke Party',                   'Pick a song, grab the microphone and sing. Arabic and English playlists.'),
('Karaoke',          1, 'Karaoke Battle',                  'Singers compete in three rounds and the crowd votes for the winner.'),
('Stand-up Comedy',  0, 'Stand-up Comedy Show',            'Four local comedians perform new material in Arabic and English.'),
('Stand-up Comedy',  1, 'Open Comedy Stage',               'New comedians try five minutes each, followed by a headline act.'),
('DJ Night',         0, 'House Music DJ Set',              'A guest DJ plays house and deep house until closing time.'),
('DJ Night',         1, 'Retro Hits DJ Set',               'Dance to the biggest hits of the eighties, nineties and two thousands.'),
('Themed Night',     0, 'Masquerade Evening',              'Come in a mask. Themed decorations, music and a prize for the best costume.'),
('Themed Night',     1, 'Lebanese Heritage Evening',       'Traditional music, dabke and local dishes for one evening.'),
('Happy Hour',       0, 'Sunset Happy Hour',               'Half price on selected drinks and snacks from six to eight.'),
('Happy Hour',       1, 'Student Discount Evening',        'Show a student card and get thirty percent off the whole menu.'),
('Open Mic',         0, 'Open Mic Session',                'Poets, singers and storytellers share the stage. Sign up at the door.'),
('Open Mic',         1, 'Songwriters Open Mic',            'Original songs only. Each artist plays two songs.'),
('Board Games',      0, 'Board Game Evening',              'Over fifty board games on the shelves and hosts who explain the rules.'),
('Board Games',      1, 'Chess and Backgammon Tournament', 'A friendly knockout tournament with small prizes.'),
('Sports Screening', 0, 'Football Match Screening',        'Watch the big match live on the large screen with match-day offers.'),
('Sports Screening', 1, 'Basketball Finals Screening',     'The finals shown live with commentary and special menu offers.');

-- Each venue alternates between two categories (Slot % 2) and between the two titles (Slot / 2 % 2).
-- Events start between 18:00 and 21:00 and last 2 or 3 hours, depending on the venue.
-- Capacity is 150, 175, 200, 225 or 250.
INSERT INTO dbo.Events (VenueID, CategoryID, Title, Description, StartTime, EndTime, Capacity)
SELECT
    v.VenueID,
    c.CategoryID,
    t.Title + ' at ' + v.Name,
    t.Description,
    DATEADD(HOUR, 18 + v.VenueID % 4,                 DATEADD(DAY, s.DayOffset, @Midnight)),
    DATEADD(HOUR, 20 + v.VenueID % 4 + v.VenueID % 2, DATEADD(DAY, s.DayOffset, @Midnight)),
    150 + 25 * (v.VenueID % 5)
FROM dbo.Venues AS v
CROSS JOIN @Slots AS s
JOIN dbo.Categories AS c ON c.CategoryID = 1 + (v.VenueID + s.Slot % 2) % 10
JOIN @EventTexts    AS t ON t.CategoryName = c.Name AND t.Variant = (s.Slot / 2) % 2
ORDER BY v.VenueID, s.Slot;   -- so venue 1 has events 1-10, venue 2 has events 11-20, and so on

-- 100 cancelled events: every second venue cancelled its event that was due in three days.
UPDATE dbo.Events
SET Status      = 'Cancelled',
    CancelledAt = DATEADD(DAY, -1, @Now)
WHERE VenueID % 2 = 0
  AND StartTime >= DATEADD(DAY, 3, @Midnight);

-- 200 featured events: one venue in four features its events from today onwards.
-- (Those are odd-numbered venues, so none of these events is cancelled.)
UPDATE dbo.Events
SET FeaturedUntil = EndTime
WHERE VenueID % 4 = 1
  AND StartTime >= @Midnight;

------------------------------------------------------------------------------------------------------------
-- 7. Bookings: 3,000
--    Performer N always plays at venue N, and even venues have a second act (performer N + 250).
--    A venue never has two events on the same day, so no performer is double-booked.
------------------------------------------------------------------------------------------------------------

INSERT INTO dbo.EventPerformers (EventID, PerformerID, HostingFee)
SELECT e.EventID, e.VenueID, 50 + 25 * (e.VenueID % 5)
FROM dbo.Events AS e;

INSERT INTO dbo.EventPerformers (EventID, PerformerID, HostingFee)
SELECT e.EventID, e.VenueID + 250, 50 + 25 * (e.VenueID % 5)
FROM dbo.Events AS e
WHERE e.VenueID % 2 = 0;

------------------------------------------------------------------------------------------------------------
-- 8. Reservations: 300,000 = 2,000 events x 150 seats
--    #Seats says which visitor holds which seat. Visitors are dealt out in order, like cards:
--    event 1 gets visitors 1-150, event 2 gets 151-300, and so on, starting again after the last visitor.
--    150 visitors in a row are all different, so nobody holds two seats at the same event.
------------------------------------------------------------------------------------------------------------

CREATE TABLE #Seats
(
    EventID    INT NOT NULL,
    SeatNumber INT NOT NULL,
    UserID     INT NOT NULL,
    PRIMARY KEY (EventID, SeatNumber)
);

INSERT INTO #Seats (EventID, SeatNumber, UserID)
SELECT
    e.EventID,
    seat.value,
    @FirstVisitorID + ((e.EventID - 1) * @SeatsPerEvent + (seat.value - 1)) % @VisitorCount
FROM dbo.Events AS e
CROSS JOIN GENERATE_SERIES(1, @SeatsPerEvent) AS seat;

-- Reservations were made about five days before the event, ten minutes apart.
--   Cancelled event      -> all 150 reservations were cancelled with it
--   Seats 141 to 150     -> the visitor cancelled twelve hours after reserving
--   Everything else      -> Active
INSERT INTO dbo.Reservations (EventID, UserID, Status, CreatedAt, CancelledAt)
SELECT
    s.EventID,
    s.UserID,
    CASE WHEN e.Status = 'Cancelled' OR s.SeatNumber > 140 THEN 'Cancelled' ELSE 'Active' END,
    DATEADD(MINUTE, -10 * s.SeatNumber, DATEADD(DAY, -5, e.StartTime)),
    CASE
        WHEN e.Status = 'Cancelled' THEN e.CancelledAt
        WHEN s.SeatNumber > 140     THEN DATEADD(HOUR, 12, DATEADD(MINUTE, -10 * s.SeatNumber, DATEADD(DAY, -5, e.StartTime)))
        ELSE NULL
    END
FROM #Seats AS s
JOIN dbo.Events AS e ON e.EventID = s.EventID
ORDER BY s.EventID, s.SeatNumber;

-- ReservedCount is counted from the real rows, not assumed.
WITH ActiveCounts AS
(
    SELECT EventID, COUNT(*) AS ActiveCount
    FROM dbo.Reservations
    WHERE Status = 'Active'
    GROUP BY EventID
)
UPDATE e
SET e.ReservedCount = ac.ActiveCount
FROM dbo.Events AS e
JOIN ActiveCounts AS ac ON ac.EventID = e.EventID;

------------------------------------------------------------------------------------------------------------
-- 9. Notifications: 15,000 = 100 cancelled events x 150 reservations
------------------------------------------------------------------------------------------------------------

INSERT INTO dbo.Notifications (ReservationID, Message, CreatedAt, IsRead)
SELECT
    r.ReservationID,
    'The event "' + e.Title + '" was cancelled by the venue.',
    e.CancelledAt,
    r.ReservationID % 2          -- half of them already read
FROM dbo.Reservations AS r
JOIN dbo.Events AS e ON e.EventID = r.EventID
WHERE e.Status = 'Cancelled';

------------------------------------------------------------------------------------------------------------
-- 10. Reviews: 30,000 = 1,200 past events x 25 reviewers (the visitors in seats 1 to 25, who all attended)
------------------------------------------------------------------------------------------------------------

INSERT INTO dbo.Reviews (EventID, UserID, Comment, CreatedAt)
SELECT
    s.EventID,
    s.UserID,
    CHOOSE(1 + s.UserID % 5,
           'Great atmosphere, would come again.',
           'Good event but the place was crowded.',
           'The performance was the best part.',
           'Friendly staff and easy to find.',
           'Nice evening overall.'),
    DATEADD(HOUR, 2, e.EndTime)
FROM #Seats AS s
JOIN dbo.Events AS e ON e.EventID = s.EventID
WHERE e.EndTime < @Now
  AND s.SeatNumber <= 25;

-- Scores: 120,000 = 30,000 reviews x 4 aspects.
-- Each venue has a level from 1 to 4 (VenueID % 4 + 1); every score is that level or one above (random),
-- so venues end up with clearly different average ratings.
INSERT INTO dbo.ReviewScores (ReviewID, AspectID, Score)
SELECT
    r.ReviewID,
    a.AspectID,
    1 + e.VenueID % 4 + ABS(CHECKSUM(NEWID())) % 2
FROM dbo.Reviews AS r
JOIN dbo.Events AS e ON e.EventID = r.EventID
CROSS JOIN dbo.ReviewAspects AS a;

-- AvgRating: the average of the venue-aspect scores (Service, Location) of all reviews of the venue's events.
-- The trigger in 06_triggers.sql does the same calculation for every later change.
WITH VenueAverages AS
(
    SELECT e.VenueID, AVG(CAST(rs.Score AS DECIMAL(5,2))) AS AverageScore
    FROM dbo.ReviewScores  AS rs
    JOIN dbo.ReviewAspects AS a ON a.AspectID = rs.AspectID
    JOIN dbo.Reviews       AS r ON r.ReviewID = rs.ReviewID
    JOIN dbo.Events        AS e ON e.EventID  = r.EventID
    WHERE a.AppliesTo = 'Venue'
    GROUP BY e.VenueID
)
UPDATE v
SET v.AvgRating = va.AverageScore
FROM dbo.Venues AS v
JOIN VenueAverages AS va ON va.VenueID = v.VenueID;

------------------------------------------------------------------------------------------------------------
-- 11. Payments: 5,000 = 3,000 hosting fees + 1,800 listing fees + 200 featured events
------------------------------------------------------------------------------------------------------------

-- Hosting fee: paid by the performer to the venue a week before the event, one per booking.
INSERT INTO dbo.Payments (PaymentType, Amount, PaidAt, VenueID, EventID, PerformerID)
SELECT 'HostingFee', ep.HostingFee, DATEADD(DAY, -7, e.StartTime), e.VenueID, ep.EventID, ep.PerformerID
FROM dbo.EventPerformers AS ep
JOIN dbo.Events AS e ON e.EventID = ep.EventID;

-- Listing fee: every venue paid for this month and the 8 months before, on the first day of the month.
INSERT INTO dbo.Payments (PaymentType, Amount, PaidAt, VenueID, PeriodMonth)
SELECT 'ListingFee', 100.00, DATEADD(MONTH, -m.value, @ThisMonth), v.VenueID, DATEADD(MONTH, -m.value, @ThisMonth)
FROM dbo.Venues AS v
CROSS JOIN GENERATE_SERIES(0, 8) AS m;

-- Featured event: paid six days before the event.
INSERT INTO dbo.Payments (PaymentType, Amount, PaidAt, VenueID, EventID)
SELECT 'FeaturedEvent', 25.00, DATEADD(DAY, -6, e.StartTime), e.VenueID, e.EventID
FROM dbo.Events AS e
WHERE e.FeaturedUntil IS NOT NULL;

DROP TABLE #Seats;

COMMIT;

------------------------------------------------------------------------------------------------------------
-- Row counts, as a quick check of the generated data
------------------------------------------------------------------------------------------------------------

SELECT 'Reservations' AS TableName, COUNT(*) AS Rows FROM dbo.Reservations
UNION ALL SELECT 'ReviewScores',     COUNT(*) FROM dbo.ReviewScores
UNION ALL SELECT 'Reviews',          COUNT(*) FROM dbo.Reviews
UNION ALL SELECT 'Users',            COUNT(*) FROM dbo.Users
UNION ALL SELECT 'Notifications',    COUNT(*) FROM dbo.Notifications
UNION ALL SELECT 'Payments',         COUNT(*) FROM dbo.Payments
UNION ALL SELECT 'EventPerformers',  COUNT(*) FROM dbo.EventPerformers
UNION ALL SELECT 'Events',           COUNT(*) FROM dbo.Events
UNION ALL SELECT 'Performers',       COUNT(*) FROM dbo.Performers
UNION ALL SELECT 'Venues',           COUNT(*) FROM dbo.Venues
UNION ALL SELECT 'Areas',            COUNT(*) FROM dbo.Areas
UNION ALL SELECT 'Categories',       COUNT(*) FROM dbo.Categories
UNION ALL SELECT 'PerformanceTypes', COUNT(*) FROM dbo.PerformanceTypes
UNION ALL SELECT 'ReviewAspects',    COUNT(*) FROM dbo.ReviewAspects
ORDER BY Rows DESC;
GO
