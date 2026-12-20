using System.Data;
using EventApi.Requests;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;

namespace EventApi.Controllers;

// The messages a visitor receives when the venue cancels an event they reserved (written by sp_CancelEvent).
[ApiController]
[Route("api/notifications")]
public class NotificationsController : ControllerBase
{
    private readonly string _connectionString;

    public NotificationsController(IConfiguration config)
    {
        _connectionString = config.GetConnectionString("EventApp") ?? "";
    }

    // GET /api/notifications?userId=52
    [HttpGet]
    public async Task<IActionResult> GetMyNotifications([FromQuery] int userId)
    {
        if (userId <= 0)
            return BadRequest(new { message = "Sign in first." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_GetMyNotifications", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@UserID", SqlDbType.Int).Value = userId;

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        return Ok(await RowReader.ReadAllAsync(reader));
    }

    // POST /api/notifications/read   body: { "userId": 52 }
    [HttpPost("read")]
    public async Task<IActionResult> MarkAllRead([FromBody] UserRequest request)
    {
        if (request.UserId <= 0)
            return BadRequest(new { message = "Sign in first." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_MarkNotificationsRead", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@UserID", SqlDbType.Int).Value = request.UserId;

        await conn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
        return NoContent();
    }
}
