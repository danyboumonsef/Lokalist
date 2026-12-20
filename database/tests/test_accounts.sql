-- test_accounts.sql
-- Account creation and password sign-in: tries to break each rule and prints PASS when the database refuses.
-- Run it in one window after the database is built. It leaves no trace: every test runs inside a
-- transaction that is rolled back.
--
-- Errors: 50007 to 50009 wrong input, 50313 / 50314 already taken, 50401 / 50402 sign-in refused,
-- 547 a CHECK constraint.

USE EventDiscovery;
GO
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

DECLARE @Password   NVARCHAR(100) = N'Lantern2026';
DECLARE @UserID     INT;
DECLARE @OtherID    INT;
DECLARE @Rows       INT;      -- also holds the sign-in time in ms
DECLARE @Started    DATETIME2(7);

-- What sp_RegisterUser and sp_SignIn return, caught with INSERT ... EXEC so the test can check it.
DECLARE @Account TABLE (UserID INT, Name NVARCHAR(100), Username NVARCHAR(30), Email NVARCHAR(255), Role VARCHAR(10));

------------------------------------------------------------------------------------------------------------
PRINT '';
PRINT 'CREATE AN ACCOUNT: only the salt and the hash are stored';
------------------------------------------------------------------------------------------------------------
BEGIN TRAN;
    INSERT INTO @Account
    EXEC dbo.sp_RegisterUser @Username = N'test_alex', @Email = N'test.alex@example.com', @Password = @Password;

    SELECT @UserID = UserID FROM @Account;

    SELECT UserID, Username, Email, Role,
           DATALENGTH(PasswordSalt) AS SaltBytes,
           DATALENGTH(PasswordHash) AS HashBytes,
           PasswordHash
    FROM dbo.Users
    WHERE UserID = @UserID;

    IF EXISTS (SELECT 1 FROM dbo.Users
               WHERE UserID = @UserID AND Role = 'Visitor'
                 AND DATALENGTH(PasswordSalt) = 16 AND DATALENGTH(PasswordHash) = 64)
        PRINT 'PASS  new account is a Visitor with a 16-byte salt and a 64-byte hash';
    ELSE
        PRINT 'FAIL  new account was not stored as expected';

    -- Signing in works because of this: hashing the password again with the stored salt gives the stored hash.
    IF EXISTS (SELECT 1 FROM dbo.Users
               WHERE UserID = @UserID AND PasswordHash = dbo.fn_HashPassword(@Password, PasswordSalt))
        PRINT 'PASS  fn_HashPassword(password, stored salt) = stored hash';
    ELSE
        PRINT 'FAIL  the stored hash does not match the password';

    -- Same password, second account: a different salt, so a different hash.
    DELETE FROM @Account;
    INSERT INTO @Account
    EXEC dbo.sp_RegisterUser @Username = N'test_maya', @Email = N'test.maya@example.com', @Password = @Password;
    SELECT @OtherID = UserID FROM @Account;

    IF (SELECT PasswordHash FROM dbo.Users WHERE UserID = @UserID)
    <> (SELECT PasswordHash FROM dbo.Users WHERE UserID = @OtherID)
        PRINT 'PASS  two accounts with the same password have different hashes (different salts)';
    ELSE
        PRINT 'FAIL  two accounts with the same password have the same hash';
IF @@TRANCOUNT > 0 ROLLBACK;

------------------------------------------------------------------------------------------------------------
PRINT '';
PRINT 'SIGN IN: right password only';
------------------------------------------------------------------------------------------------------------
BEGIN TRAN;
    EXEC dbo.sp_RegisterUser @Username = N'test_alex', @Email = N'test.alex@example.com', @Password = @Password;

    DELETE FROM @Account;
    SET @Started = SYSDATETIME();
    INSERT INTO @Account
    EXEC dbo.sp_SignIn @Email = N'test.alex@example.com', @Password = @Password;

    SET @Rows = DATEDIFF(MILLISECOND, @Started, SYSDATETIME());
    IF EXISTS (SELECT 1 FROM @Account WHERE Username = N'test_alex')
        PRINT CONCAT('PASS  right password signs in (took ', @Rows, ' ms: 10,000 hash rounds)');
    ELSE
        PRINT 'FAIL  right password was refused';

    -- The email is compared without regard to case (case-insensitive collation).
    DELETE FROM @Account;
    INSERT INTO @Account
    EXEC dbo.sp_SignIn @Email = N'TEST.Alex@Example.com', @Password = @Password;
    IF EXISTS (SELECT 1 FROM @Account)
        PRINT 'PASS  email in other letter case signs in';
    ELSE
        PRINT 'FAIL  email in other letter case was refused';

    BEGIN TRY
        EXEC dbo.sp_SignIn @Email = N'test.alex@example.com', @Password = N'lantern2026';
        PRINT 'FAIL  password in other letter case was accepted';
    END TRY
    BEGIN CATCH
        PRINT CONCAT(IIF(ERROR_NUMBER() = 50401, 'PASS  ', 'FAIL  '), 'password in other letter case -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
    END CATCH

    BEGIN TRY
        EXEC dbo.sp_SignIn @Email = N'test.alex@example.com', @Password = N'Wrong2026';
        PRINT 'FAIL  wrong password was accepted';
    END TRY
    BEGIN CATCH
        PRINT CONCAT(IIF(ERROR_NUMBER() = 50401, 'PASS  ', 'FAIL  '), 'wrong password -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
    END CATCH

    BEGIN TRY
        EXEC dbo.sp_SignIn @Email = N'test.alex@example.com', @Password = NULL;
        PRINT 'FAIL  NULL password was accepted';
    END TRY
    BEGIN CATCH
        PRINT CONCAT(IIF(ERROR_NUMBER() = 50401, 'PASS  ', 'FAIL  '), 'NULL password -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
    END CATCH

    BEGIN TRY
        EXEC dbo.sp_SignIn @Email = N'test.alex@example.com', @Password = N'';
        PRINT 'FAIL  empty password was accepted';
    END TRY
    BEGIN CATCH
        PRINT CONCAT(IIF(ERROR_NUMBER() = 50401, 'PASS  ', 'FAIL  '), 'empty password -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
    END CATCH

    BEGIN TRY
        EXEC dbo.sp_SignIn @Email = N'nobody@example.com', @Password = @Password;
        PRINT 'FAIL  unknown email was accepted';
    END TRY
    BEGIN CATCH
        PRINT CONCAT(IIF(ERROR_NUMBER() = 50401, 'PASS  ', 'FAIL  '), 'unknown email, same message -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
    END CATCH

    BEGIN TRY
        EXEC dbo.sp_SignIn @Email = N''' OR 1=1 --', @Password = N''' OR 1=1 --';
        PRINT 'FAIL  injection text signed in';
    END TRY
    BEGIN CATCH
        PRINT CONCAT(IIF(ERROR_NUMBER() = 50401, 'PASS  ', 'FAIL  '), '''' + ' OR 1=1 -- as email and password -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
    END CATCH

    -- A generated account has no password, so the password sign-in has nothing to compare with.
    BEGIN TRY
        EXEC dbo.sp_SignIn @Email = N'visitor1@example.com', @Password = @Password;
        PRINT 'FAIL  an account without a password signed in with a password';
    END TRY
    BEGIN CATCH
        PRINT CONCAT(IIF(ERROR_NUMBER() = 50401, 'PASS  ', 'FAIL  '), 'account without a password -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
    END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

------------------------------------------------------------------------------------------------------------
PRINT '';
PRINT 'NO WAY AROUND THE PASSWORD: "sign in as" refuses an account that has one';
------------------------------------------------------------------------------------------------------------
BEGIN TRAN;
    EXEC dbo.sp_RegisterUser @Username = N'test_alex', @Email = N'test.alex@example.com', @Password = @Password;

    BEGIN TRY
        EXEC dbo.sp_GetUserByEmail @Email = N'test.alex@example.com';
        PRINT 'FAIL  "sign in as" let an account with a password in';
    END TRY
    BEGIN CATCH
        PRINT CONCAT(IIF(ERROR_NUMBER() = 50402, 'PASS  ', 'FAIL  '), '"sign in as" on an account with a password -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
    END CATCH

    DELETE FROM @Account;
    INSERT INTO @Account
    EXEC dbo.sp_GetUserByEmail @Email = N'owner1@example.com';
    IF EXISTS (SELECT 1 FROM @Account WHERE Role = 'Owner')
        PRINT 'PASS  "sign in as" still works for a business account (unchanged)';
    ELSE
        PRINT 'FAIL  "sign in as" no longer works for a business account';
IF @@TRANCOUNT > 0 ROLLBACK;

------------------------------------------------------------------------------------------------------------
PRINT '';
PRINT 'ONE ACCOUNT PER EMAIL AND PER USERNAME (any letter case)';
------------------------------------------------------------------------------------------------------------
-- A refused registration runs the procedure's ROLLBACK, which undoes the whole test transaction, setup
-- included. So each attempt gets its own transaction and its own setup.
BEGIN TRAN;
    EXEC dbo.sp_RegisterUser @Username = N'test_alex', @Email = N'test.alex@example.com', @Password = @Password;

    BEGIN TRY
        EXEC dbo.sp_RegisterUser @Username = N'test_other', @Email = N'TEST.ALEX@example.com', @Password = @Password;
        PRINT 'FAIL  a second account with the same email was created';
    END TRY
    BEGIN CATCH
        PRINT CONCAT(IIF(ERROR_NUMBER() = 50313, 'PASS  ', 'FAIL  '), 'same email in capitals -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
    END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
    EXEC dbo.sp_RegisterUser @Username = N'test_alex', @Email = N'test.alex@example.com', @Password = @Password;

    BEGIN TRY
        EXEC dbo.sp_RegisterUser @Username = N'Test_Alex', @Email = N'someone.else@example.com', @Password = @Password;
        PRINT 'FAIL  a second account with the same username was created';
    END TRY
    BEGIN CATCH
        PRINT CONCAT(IIF(ERROR_NUMBER() = 50314, 'PASS  ', 'FAIL  '), 'same username in other case -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
    END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
    BEGIN TRY
        EXEC dbo.sp_RegisterUser @Username = N'visitor1', @Email = N'new.person@example.com', @Password = @Password;
        PRINT 'FAIL  the username of a generated account was taken again';
    END TRY
    BEGIN CATCH
        PRINT CONCAT(IIF(ERROR_NUMBER() = 50314, 'PASS  ', 'FAIL  '), 'username of a generated account -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
    END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

------------------------------------------------------------------------------------------------------------
PRINT '';
PRINT 'INPUT RULES: username, email, password';
------------------------------------------------------------------------------------------------------------
DECLARE @Bad TABLE (Number INT IDENTITY, Username NVARCHAR(30), Email NVARCHAR(255), Password NVARCHAR(100),
                    Expected INT, Label VARCHAR(60));
INSERT INTO @Bad (Username, Email, Password, Expected, Label) VALUES
    (N'ab',          N'a1@example.com', N'Lantern2026', 50007, 'username of 2 characters'),
    (N'alex s',      N'a2@example.com', N'Lantern2026', 50007, 'username with a space'),
    (N'alex''--',    N'a3@example.com', N'Lantern2026', 50007, 'username with a quote'),
    (N'   ',         N'a4@example.com', N'Lantern2026', 50007, 'username of spaces only'),
    (NULL,           N'a5@example.com', N'Lantern2026', 50007, 'no username'),
    (N'test_ok',     N'alex',           N'Lantern2026', 50008, 'email without @'),
    (N'test_ok',     N'alex@mail',      N'Lantern2026', 50008, 'email without a dot after @'),
    (N'test_ok',     N'a6@example.com', N'Short1',      50009, 'password of 6 characters'),
    (N'test_ok',     N'a7@example.com', N'onlyletters', 50009, 'password without a digit'),
    (N'test_ok',     N'a8@example.com', N'12345678',    50009, 'password without a letter'),
    (N'test_ok',     N'a9@example.com', N'Abc1        ', 50009, 'password of 4 characters + spaces'),
    (N'test_ok',     N'a0@example.com', NULL,           50009, 'no password');

DECLARE @i INT = 1, @Count INT = (SELECT COUNT(*) FROM @Bad);
DECLARE @U NVARCHAR(30), @E NVARCHAR(255), @P NVARCHAR(100), @Expected INT, @Label VARCHAR(60);
WHILE @i <= @Count
BEGIN
    SELECT @U = Username, @E = Email, @P = Password, @Expected = Expected, @Label = Label FROM @Bad WHERE Number = @i;
    BEGIN TRAN;
    BEGIN TRY
        EXEC dbo.sp_RegisterUser @Username = @U, @Email = @E, @Password = @P;
        PRINT CONCAT('FAIL  ', @Label, ' was accepted');
    END TRY
    BEGIN CATCH
        PRINT CONCAT(IIF(ERROR_NUMBER() = @Expected, 'PASS  ', 'FAIL  '), @Label, ' -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
    END CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    SET @i += 1;
END

------------------------------------------------------------------------------------------------------------
PRINT '';
PRINT 'THE TABLE ITSELF: a hash without its salt is refused even without the procedure';
------------------------------------------------------------------------------------------------------------
BEGIN TRAN;
BEGIN TRY
    INSERT INTO dbo.Users (Name, Username, Email, PasswordHash)
    VALUES (N'No salt', N'test_nosalt', N'nosalt@example.com', CRYPT_GEN_RANDOM(64));
    PRINT 'FAIL  a hash without a salt was stored';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 547, 'PASS  ', 'FAIL  '), 'hash without salt -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

BEGIN TRAN;
BEGIN TRY
    INSERT INTO dbo.Users (Name, Username, Email) VALUES (N'Bad', N'bad name!', N'bad@example.com');
    PRINT 'FAIL  a username with a forbidden character was stored';
END TRY
BEGIN CATCH
    PRINT CONCAT(IIF(ERROR_NUMBER() = 547, 'PASS  ', 'FAIL  '), 'username with ! and a space, direct INSERT -> ', ERROR_NUMBER(), ' ', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

PRINT '';
PRINT 'Done. Every line above should start with PASS.';
GO
