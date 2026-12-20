using System.Data;
using EventApi.Requests;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;

namespace EventApi.Controllers;

// A visitor's reservations: list, reserve, cancel.
[ApiController]
[Route("api/reservations")]
public class ReservationsController : ControllerBase
{
    private readonly string _connectionString;

    public ReservationsController(IConfiguration config)
    {
        _connectionString = config.GetConnectionString("EventApp") ?? "";
    }

    // GET /api/reservations?userId=52&status=Active
    // Key query 1 on the large Reservations table (see sp_GetMyReservations in 05_procedures_read.sql).
    [HttpGet]
    public async Task<IActionResult> GetMyReservations([FromQuery] int userId, [FromQuery] string status = "Active")
    {
        if (userId <= 0)
            return BadRequest(new { message = "Sign in first." });
        if (status != "Active" && status != "Cancelled")
            return BadRequest(new { message = "Status must be Active or Cancelled." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_GetMyReservations", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@UserID", SqlDbType.Int).Value = userId;
        cmd.Parameters.Add("@Status", SqlDbType.VarChar, 10).Value = status;

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        return Ok(await RowReader.ReadAllAsync(reader));
    }

    // POST /api/reservations   body: { "userId": 52, "eventId": 7 }
    // Two tabs reserving the last place at once: sp_ReserveSpot locks the event row (UPDLOCK, HOLDLOCK),
    // so the second call waits, then sees the event is full and throws 50303, answered as 409.
    [HttpPost]
    public async Task<IActionResult> ReserveSpot([FromBody] ReserveSpotRequest request)
    {
        if (request.UserId <= 0)
            return BadRequest(new { message = "Sign in first." });
        if (request.EventId <= 0)
            return NotFound(new { message = "Event not found." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_ReserveSpot", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@UserID", SqlDbType.Int).Value = request.UserId;
        cmd.Parameters.Add("@EventID", SqlDbType.Int).Value = request.EventId;

        await conn.OpenAsync();
        // The procedure ends with SELECT @ReservationID AS ReservationID: one value, so ExecuteScalar
        int reservationId = Convert.ToInt32(await cmd.ExecuteScalarAsync());
        return Ok(new { reservationId });
    }

    // POST /api/reservations/101/cancel   body: { "userId": 52 }
    // POST and not DELETE: the row is never deleted, its Status becomes Cancelled (rule 4).
    [HttpPost("{id:int}/cancel")]
    public async Task<IActionResult> CancelReservation(int id, [FromBody] UserRequest request)
    {
        if (id <= 0)
            return NotFound(new { message = "Reservation not found." });
        if (request.UserId <= 0)
            return BadRequest(new { message = "Sign in first." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_CancelReservation", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@UserID", SqlDbType.Int).Value = request.UserId;
        cmd.Parameters.Add("@ReservationID", SqlDbType.Int).Value = id;

        await conn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
        return NoContent();
    }
}
