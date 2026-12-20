using System.Data;
using EventApi.Requests;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;

namespace EventApi.Controllers;

// What a venue owner does with events: post, edit, cancel, feature, book a performer, see who reserved.
// Every request carries ownerId. The procedure checks it against the venue's real owner and the listing fee
// (sp_CheckVenueOwner, sp_CheckListingFeePaid), so the rule holds even if someone calls the API directly.
[ApiController]
[Route("api/events")]
public class OwnerEventsController : ControllerBase
{
    private readonly string _connectionString;

    public OwnerEventsController(IConfiguration config)
    {
        _connectionString = config.GetConnectionString("EventApp") ?? "";
    }

    // POST /api/events
    [HttpPost]
    public async Task<IActionResult> PostEvent([FromBody] PostEventRequest request)
    {
        if (request.OwnerId <= 0 || request.VenueId <= 0 || request.CategoryId <= 0)
            return BadRequest(new { message = "Owner, venue and category are required." });

        string? problem = CheckEventFields(request.Title, request.Description, request.StartTime, request.EndTime, request.Capacity);
        if (problem != null)
            return BadRequest(new { message = problem });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_PostEvent", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@OwnerID", SqlDbType.Int).Value = request.OwnerId;
        cmd.Parameters.Add("@VenueID", SqlDbType.Int).Value = request.VenueId;
        cmd.Parameters.Add("@CategoryID", SqlDbType.Int).Value = request.CategoryId;
        cmd.Parameters.Add("@Title", SqlDbType.NVarChar, 150).Value = request.Title.Trim();
        cmd.Parameters.Add("@Description", SqlDbType.NVarChar, 1000).Value = EmptyToNull(request.Description);
        cmd.Parameters.Add("@StartTime", SqlDbType.DateTime2).Value = request.StartTime;
        cmd.Parameters.Add("@EndTime", SqlDbType.DateTime2).Value = request.EndTime;
        cmd.Parameters.Add("@Capacity", SqlDbType.Int).Value = request.Capacity;

        await conn.OpenAsync();
        // The procedure ends with SELECT @EventID AS EventID: one value, so ExecuteScalar
        int eventId = Convert.ToInt32(await cmd.ExecuteScalarAsync());
        return Ok(new { eventId });
    }

    // PUT /api/events/12
    // Optimistic concurrency: the procedure only updates WHERE RowVer = @RowVer. If another owner saved
    // in between, it throws 50306 and SqlErrorFilter answers 409 "changed by someone else, reload".
    [HttpPut("{id:int}")]
    public async Task<IActionResult> UpdateEvent(int id, [FromBody] UpdateEventRequest request)
    {
        if (id <= 0)
            return NotFound(new { message = "Event not found." });
        if (request.OwnerId <= 0 || request.CategoryId <= 0)
            return BadRequest(new { message = "Owner and category are required." });
        if (request.RowVer == null || request.RowVer.Length != 8)
            return BadRequest(new { message = "The event version is missing. Reload the event and try again." });

        string? problem = CheckEventFields(request.Title, request.Description, request.StartTime, request.EndTime, request.Capacity);
        if (problem != null)
            return BadRequest(new { message = problem });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_UpdateEvent", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@OwnerID", SqlDbType.Int).Value = request.OwnerId;
        cmd.Parameters.Add("@EventID", SqlDbType.Int).Value = id;
        cmd.Parameters.Add("@CategoryID", SqlDbType.Int).Value = request.CategoryId;
        cmd.Parameters.Add("@Title", SqlDbType.NVarChar, 150).Value = request.Title.Trim();
        cmd.Parameters.Add("@Description", SqlDbType.NVarChar, 1000).Value = EmptyToNull(request.Description);
        cmd.Parameters.Add("@StartTime", SqlDbType.DateTime2).Value = request.StartTime;
        cmd.Parameters.Add("@EndTime", SqlDbType.DateTime2).Value = request.EndTime;
        cmd.Parameters.Add("@Capacity", SqlDbType.Int).Value = request.Capacity;
        cmd.Parameters.Add("@RowVer", SqlDbType.Binary, 8).Value = request.RowVer;

        await conn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
        return NoContent();
    }

    // POST /api/events/12/cancel   body: { "ownerId": 2 }
    // sp_CancelEvent is the big transaction: event + all its reservations + one notification each, or nothing.
    [HttpPost("{id:int}/cancel")]
    public async Task<IActionResult> CancelEvent(int id, [FromBody] OwnerRequest request)
    {
        if (id <= 0)
            return NotFound(new { message = "Event not found." });
        if (request.OwnerId <= 0)
            return BadRequest(new { message = "Owner is required." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_CancelEvent", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@OwnerID", SqlDbType.Int).Value = request.OwnerId;
        cmd.Parameters.Add("@EventID", SqlDbType.Int).Value = id;

        await conn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
        return NoContent();
    }

    // POST /api/events/12/feature   body: { "ownerId": 2 }
    [HttpPost("{id:int}/feature")]
    public async Task<IActionResult> FeatureEvent(int id, [FromBody] OwnerRequest request)
    {
        if (id <= 0)
            return NotFound(new { message = "Event not found." });
        if (request.OwnerId <= 0)
            return BadRequest(new { message = "Owner is required." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_FeatureEvent", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@OwnerID", SqlDbType.Int).Value = request.OwnerId;
        cmd.Parameters.Add("@EventID", SqlDbType.Int).Value = id;

        await conn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
        return NoContent();
    }

    // POST /api/events/12/performers   body: { "ownerId": 2, "performerId": 5, "hostingFee": 80 }
    [HttpPost("{id:int}/performers")]
    public async Task<IActionResult> BookPerformer(int id, [FromBody] BookPerformerRequest request)
    {
        if (id <= 0)
            return NotFound(new { message = "Event not found." });
        if (request.OwnerId <= 0 || request.PerformerId <= 0)
            return BadRequest(new { message = "Owner and performer are required." });
        if (request.HostingFee < 0)
            return BadRequest(new { message = "The hosting fee cannot be negative." });
        if (request.HostingFee > 99_999_999.99m)
            return BadRequest(new { message = "The hosting fee is too large." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_BookPerformer", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@OwnerID", SqlDbType.Int).Value = request.OwnerId;
        cmd.Parameters.Add("@EventID", SqlDbType.Int).Value = id;
        cmd.Parameters.Add("@PerformerID", SqlDbType.Int).Value = request.PerformerId;
        // Same type as the procedure's parameter, DECIMAL(10,2)
        var fee = cmd.Parameters.Add("@HostingFee", SqlDbType.Decimal);
        fee.Precision = 10;
        fee.Scale = 2;
        fee.Value = request.HostingFee;

        await conn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
        return NoContent();
    }

    // GET /api/events/12/attendees?ownerId=2
    // Key query 2 on the large Reservations table (see sp_GetEventAttendees in 05_procedures_read.sql).
    [HttpGet("{id:int}/attendees")]
    public async Task<IActionResult> GetAttendees(int id, [FromQuery] int ownerId)
    {
        if (id <= 0)
            return NotFound(new { message = "Event not found." });
        if (ownerId <= 0)
            return BadRequest(new { message = "Owner is required." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_GetEventAttendees", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@OwnerID", SqlDbType.Int).Value = ownerId;
        cmd.Parameters.Add("@EventID", SqlDbType.Int).Value = id;

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        return Ok(await RowReader.ReadAllAsync(reader));
    }

    // The input checks shared by "post" and "edit". Returns the problem, or null when the fields are fine.
    // The same rules are enforced again in the procedure and the table (the database is the real guard);
    // checking here first gives a clear answer without a trip to the database.
    // The lengths matter here too: ADO.NET would silently cut a longer text to the parameter's size.
    private static string? CheckEventFields(string title, string? description, DateTime startTime, DateTime endTime, int capacity)
    {
        if (string.IsNullOrWhiteSpace(title))
            return "Title is required.";
        if (title.Trim().Length > 150)
            return "The title can be 150 characters at most.";
        if (description != null && description.Length > 1000)
            return "The description can be 1000 characters at most.";
        if (startTime == default || endTime == default)
            return "Start and end times are required.";
        if (endTime <= startTime)
            return "The event must end after it starts.";
        if (capacity <= 0)
            return "Capacity must be greater than zero.";
        return null;
    }

    // An empty description is stored as NULL ("no description"), not as an empty text
    private static object EmptyToNull(string? text)
    {
        return string.IsNullOrWhiteSpace(text) ? DBNull.Value : text.Trim();
    }
}
