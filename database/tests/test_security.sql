-- test_security.sql
-- Proves least privilege: as EventApp, the app's procedures work and everything else is refused.
-- Run it after 09a and 09b, from your own (admin) connection. It changes no data.
--
-- EXECUTE AS USER switches this session to EventApp's permissions; REVERT switches back.
-- Error 229 is "permission denied".

USE EventDiscovery;
GO
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

EXECUTE AS USER = 'EventApp';
PRINT 'Running as: ' + USER_NAME();

DECLARE @Rows INT;

-- 1. A granted read procedure works.
BEGIN TRY
    EXEC dbo.sp_GetAreas;
    PRINT 'PASS  1. EXEC sp_GetAreas is allowed';
END TRY
BEGIN CATCH
    PRINT CONCAT('FAIL  1. EXEC sp_GetAreas: ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH

-- 2. A granted procedure that uses the function and the full-text index works.
BEGIN TRY
    EXEC dbo.sp_SearchEvents @SearchText = N'trivia';
    PRINT 'PASS  2. EXEC sp_SearchEvents is allowed';
END TRY
BEGIN CATCH
    PRINT CONCAT('FAIL  2. EXEC sp_SearchEvents: ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH

-- 3. Reading a table directly is refused.
BEGIN TRY
    SELECT @Rows = COUNT(*) FROM dbo.Users;
    PRINT 'FAIL  3. SELECT on Users was allowed';
END TRY
BEGIN CATCH
    PRINT CONCAT('PASS  3. SELECT on Users refused: ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH

-- 4. Changing a table directly is refused.
BEGIN TRY
    UPDATE dbo.Events SET Capacity = 1 WHERE EventID = 1;
    PRINT 'FAIL  4. UPDATE on Events was allowed';
END TRY
BEGIN CATCH
    PRINT CONCAT('PASS  4. UPDATE on Events refused: ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH

BEGIN TRY
    DELETE FROM dbo.Reservations WHERE ReservationID = 1;
    PRINT 'FAIL  5. DELETE on Reservations was allowed';
END TRY
BEGIN CATCH
    PRINT CONCAT('PASS  5. DELETE on Reservations refused: ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH

BEGIN TRY
    INSERT INTO dbo.Payments (PaymentType, Amount, VenueID, PeriodMonth) VALUES ('ListingFee', 1, 1, '2020-01-01');
    PRINT 'FAIL  6. INSERT on Payments was allowed';
END TRY
BEGIN CATCH
    PRINT CONCAT('PASS  6. INSERT on Payments refused: ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH

-- 7. An internal procedure that was not granted is refused.
BEGIN TRY
    EXEC dbo.sp_CheckVenueOwner @OwnerID = 2, @VenueID = 1;
    PRINT 'FAIL  7. EXEC sp_CheckVenueOwner was allowed';
END TRY
BEGIN CATCH
    PRINT CONCAT('PASS  7. EXEC sp_CheckVenueOwner refused: ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH

-- 8. Dropping a table is refused.
BEGIN TRY
    EXEC ('DROP TABLE dbo.Notifications');
    PRINT 'FAIL  8. DROP TABLE was allowed';
END TRY
BEGIN CATCH
    PRINT CONCAT('PASS  8. DROP TABLE refused: ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH

-- 9. The password hashes cannot be read, even though the app signs people in with them.
DECLARE @Hash BINARY(64);
BEGIN TRY
    SELECT TOP (1) @Hash = PasswordHash FROM dbo.Users WHERE PasswordHash IS NOT NULL;
    PRINT 'FAIL  9. SELECT PasswordHash was allowed';
END TRY
BEGIN CATCH
    PRINT CONCAT('PASS  9. SELECT PasswordHash refused: ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH

-- 10. The hash function cannot be called directly (only from inside sp_RegisterUser and sp_SignIn).
BEGIN TRY
    SET @Hash = dbo.fn_HashPassword(N'guess', 0x00);
    PRINT 'FAIL  10. fn_HashPassword was allowed';
END TRY
BEGIN CATCH
    PRINT CONCAT('PASS  10. fn_HashPassword refused: ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH

-- 11. sp_SignIn is allowed: a wrong password gets the procedure's own answer (50401), not "permission denied".
BEGIN TRY
    EXEC dbo.sp_SignIn @Email = N'visitor1@example.com', @Password = N'NotThePassword1';
    PRINT 'FAIL  11. sp_SignIn accepted a wrong password';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 50401, 'PASS  ', 'FAIL  '), '11. EXEC sp_SignIn is allowed, wrong password -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH

REVERT;
PRINT 'Back to: ' + USER_NAME();
GO
