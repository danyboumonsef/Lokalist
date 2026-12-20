-- 09b_security_permissions.sql
-- Least privilege: what the EventApp account may do in this database.
--
-- It gets EXECUTE on the procedures the API calls, and nothing else:
--   * no SELECT, INSERT, UPDATE or DELETE on any table
--   * not a member of db_datareader, db_datawriter or db_owner
--
-- How can a procedure read a table that EventApp cannot? The procedures and the tables have the same owner
-- (dbo). When the owner is the same, SQL Server checks the permission on the procedure only and does not
-- check the tables it uses. This is called ownership chaining.
--
-- So even if the API were tricked into sending SQL of an attacker's choice, that SQL would run as EventApp
-- and "SELECT * FROM Users" would be refused.
--
-- Re-runnable. Run it again whenever a procedure is added, and add its GRANT line below.
-- When the app stops using a procedure, remove its line and run  REVOKE EXECUTE ON dbo.<name> FROM EventApp;

USE EventDiscovery;
GO

IF SUSER_ID('EventApp') IS NULL
    THROW 50000, 'The EventApp login does not exist yet. Run 09a_security_login.sql first.', 1;

-- The database user is what lets the login into this database.
IF DATABASE_PRINCIPAL_ID('EventApp') IS NULL
    CREATE USER EventApp FOR LOGIN EventApp;

-- Lists for dropdowns
GRANT EXECUTE ON dbo.sp_GetAreas              TO EventApp;
GRANT EXECUTE ON dbo.sp_GetCategories         TO EventApp;
GRANT EXECUTE ON dbo.sp_GetPerformers         TO EventApp;
GRANT EXECUTE ON dbo.sp_GetReviewAspects      TO EventApp;

-- Accounts and signing in
GRANT EXECUTE ON dbo.sp_RegisterUser          TO EventApp;
GRANT EXECUTE ON dbo.sp_SignIn                TO EventApp;
GRANT EXECUTE ON dbo.sp_GetUserByEmail        TO EventApp;

-- Visitor pages
GRANT EXECUTE ON dbo.sp_GetEventsToday        TO EventApp;
GRANT EXECUTE ON dbo.sp_SearchEvents          TO EventApp;
GRANT EXECUTE ON dbo.sp_GetEventDetails       TO EventApp;
GRANT EXECUTE ON dbo.sp_GetEventPerformers    TO EventApp;
GRANT EXECUTE ON dbo.sp_GetMyReservations     TO EventApp;
GRANT EXECUTE ON dbo.sp_GetMyNotifications    TO EventApp;
GRANT EXECUTE ON dbo.sp_GetReviewableEvents   TO EventApp;
GRANT EXECUTE ON dbo.sp_GetVenueReviews       TO EventApp;
GRANT EXECUTE ON dbo.sp_ReserveSpot           TO EventApp;
GRANT EXECUTE ON dbo.sp_CancelReservation     TO EventApp;
GRANT EXECUTE ON dbo.sp_MarkNotificationsRead TO EventApp;
GRANT EXECUTE ON dbo.sp_AddReview             TO EventApp;

-- Owner pages
GRANT EXECUTE ON dbo.sp_GetOwnerVenues        TO EventApp;
GRANT EXECUTE ON dbo.sp_GetVenueEvents        TO EventApp;
GRANT EXECUTE ON dbo.sp_GetEventAttendees     TO EventApp;
GRANT EXECUTE ON dbo.sp_PayListingFee         TO EventApp;
GRANT EXECUTE ON dbo.sp_PostEvent             TO EventApp;
GRANT EXECUTE ON dbo.sp_UpdateEvent           TO EventApp;
GRANT EXECUTE ON dbo.sp_FeatureEvent          TO EventApp;
GRANT EXECUTE ON dbo.sp_CancelEvent           TO EventApp;
GRANT EXECUTE ON dbo.sp_BookPerformer         TO EventApp;

-- Admin page
GRANT EXECUTE ON dbo.sp_TopVenuesByCategory   TO EventApp;
GRANT EXECUTE ON dbo.sp_RevenueReport         TO EventApp;

-- Not granted on purpose:
--   sp_CheckVenueOwner, sp_CheckListingFeePaid   only called from inside other procedures
--   fn_EventsToday                               only used inside sp_GetEventsToday
--   fn_HashPassword                              only used inside sp_RegisterUser and sp_SignIn
--
-- The password hashes are in Users, which EventApp cannot read. sp_SignIn and sp_RegisterUser never return
-- them, so even the API never sees a hash.

-- Everything EventApp is allowed to do, as proof: 30 EXECUTE rows plus CONNECT, and no table.
SELECT pr.permission_name AS Permission,
       pr.state_desc      AS State,
       ISNULL(o.name, '(database)') AS OnObject,
       ISNULL(o.type_desc, '')      AS ObjectType
FROM sys.database_permissions AS pr
LEFT JOIN sys.objects AS o ON o.object_id = pr.major_id AND pr.class = 1
WHERE pr.grantee_principal_id = DATABASE_PRINCIPAL_ID('EventApp')
ORDER BY ObjectType, OnObject;
GO
