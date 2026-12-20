-- test_register_race_B.sql   (window B)
-- Run this within 10 seconds of starting test_register_race_A.sql. See that file for the explanation.

USE EventDiscovery;
GO
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

DECLARE @Started DATETIME2(3) = SYSDATETIME();

PRINT 'B: creating an account with the same email...';

BEGIN TRY
    EXEC dbo.sp_RegisterUser @Username = N'race_b', @Email = N'race@example.com', @Password = N'RaceTest2026';
    PRINT 'B: created. This is only expected when window A was not running.';
END TRY
BEGIN CATCH
    PRINT CONCAT('B: refused -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH

PRINT CONCAT('B: waited ', DATEDIFF(SECOND, @Started, SYSDATETIME()), ' seconds for window A.');

-- The proof: one account with this email, and it is A's.
SELECT UserID, Username, Email FROM dbo.Users WHERE Email = N'race@example.com';
GO
