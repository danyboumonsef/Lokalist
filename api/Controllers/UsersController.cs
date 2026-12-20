using System.Data;
using EventApi.Requests;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;

namespace EventApi.Controllers;

// Accounts: create one, sign in with a password, or "sign in as" for the accounts that have no password.
//
// The password is never hashed, stored or logged here. It is passed to the procedure as a typed parameter,
// and the database hashes it (fn_HashPassword). The connection to SQL Server is encrypted (Microsoft.Data.SqlClient
// encrypts by default), so the password does not cross the network as plain text.
// All three are POST, so the email and the password travel in the body and not in the address (where they
// would end up in logs and in the browser history).
[ApiController]
[Route("api/users")]
public class UsersController : ControllerBase
{
    private readonly string _connectionString;

    public UsersController(IConfiguration config)
    {
        _connectionString = config.GetConnectionString("EventApp") ?? "";
    }

    // POST /api/users/register   body: { "username": "alex", "email": "alex@example.com", "password": "..." }
    // Creates a visitor account and answers with it, so the page can sign it in at once.
    [HttpPost("register")]
    public async Task<IActionResult> Register([FromBody] RegisterRequest request)
    {
        string username = request.Username.Trim();
        string email = request.Email.Trim();
        string password = request.Password; // not trimmed: spaces are part of a password

        // The same limits as the parameter sizes below. Without these checks, a longer value would be cut
        // to fit the parameter without any error.
        if (username.Length < 3 || username.Length > 30)
            return BadRequest(new { message = "The username needs 3 to 30 characters." });
        if (email == "" || email.Length > 255)
            return BadRequest(new { message = "Enter a valid email address." });
        if (password.Length < 8 || password.Length > 100)
            return BadRequest(new { message = "The password needs 8 to 100 characters." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_RegisterUser", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@Username", SqlDbType.NVarChar, 30).Value = username;
        cmd.Parameters.Add("@Email", SqlDbType.NVarChar, 255).Value = email;
        cmd.Parameters.Add("@Password", SqlDbType.NVarChar, 100).Value = password;

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        return Ok(await RowReader.ReadFirstAsync(reader));
    }

    // POST /api/users/sign-in   body: { "email": "alex@example.com", "password": "..." }
    // A wrong password or an unknown email: sp_SignIn throws 50401, answered as 401 with its message.
    [HttpPost("sign-in")]
    public async Task<IActionResult> SignIn([FromBody] SignInRequest request)
    {
        string email = request.Email.Trim();
        if (email == "" || email.Length > 255)
            return BadRequest(new { message = "Enter a valid email address." });
        if (request.Password == "")
            return BadRequest(new { message = "Enter your password." });
        if (request.Password.Length > 100)
            return Unauthorized(new { message = "Email or password is incorrect." }); // no account has one this long

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_SignIn", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@Email", SqlDbType.NVarChar, 255).Value = email;
        cmd.Parameters.Add("@Password", SqlDbType.NVarChar, 100).Value = request.Password;

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        return Ok(await RowReader.ReadFirstAsync(reader));
    }

    // POST /api/users/sign-in-as   body: { "email": "owner1@example.com" }
    // "Sign in as": the email alone picks the account. Used by the business sign-in page and the demo buttons.
    // For an account that has a password, sp_GetUserByEmail throws 50402 (answered 401): no way around the password.
    [HttpPost("sign-in-as")]
    public async Task<IActionResult> SignInAs([FromBody] SignInAsRequest request)
    {
        string email = request.Email.Trim();
        if (email == "" || email.Length > 255)
            return BadRequest(new { message = "Enter a valid email address." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_GetUserByEmail", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@Email", SqlDbType.NVarChar, 255).Value = email;

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        var user = await RowReader.ReadFirstAsync(reader);

        if (user == null)
            return NotFound(new { message = "No user has this email." });

        return Ok(user);
    }
}
