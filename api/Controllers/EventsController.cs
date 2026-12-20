using System.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;

namespace EventApi.Controllers;

// What any visitor can see about events: today's list, search, one event and its performers.
// The owner's actions on events are in OwnerEventsController.
[ApiController]
[Route("api/events")]
public class EventsController : ControllerBase
{
    private readonly string _connectionString;

    public EventsController(IConfiguration config)
    {
        _connectionString = config.GetConnectionString("EventApp") ?? "";
    }

    // GET /api/events/today?areaId=3&categoryId=2     (categoryId left out = every category)
    [HttpGet("today")]
    public async Task<IActionResult> GetToday([FromQuery] int areaId, [FromQuery] int? categoryId)
    {
        if (areaId <= 0)
            return BadRequest(new { message = "Choose an area." });
        if (categoryId <= 0)
            return BadRequest(new { message = "The category is not valid." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_GetEventsToday", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@AreaID", SqlDbType.Int).Value = areaId;
        // C# null is not SQL NULL: a missing category must be sent as DBNull.Value
        cmd.Parameters.Add("@CategoryID", SqlDbType.Int).Value = (object?)categoryId ?? DBNull.Value;

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        return Ok(await RowReader.ReadAllAsync(reader));
    }

    // GET /api/events/search?q=jazz
    // The text goes to the procedure as a parameter value, never into SQL text, so ' OR 1=1 -- is just
    // searched for as words and finds nothing. sp_SearchEvents (08_fulltext.sql) explains the rest.
    [HttpGet("search")]
    public async Task<IActionResult> Search([FromQuery] string? q)
    {
        if (string.IsNullOrWhiteSpace(q))
            return Ok(new List<object>());
        if (q.Length > 100)
            return BadRequest(new { message = "The search text can be 100 characters at most." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_SearchEvents", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@SearchText", SqlDbType.NVarChar, 100).Value = q.Trim();

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        return Ok(await RowReader.ReadAllAsync(reader));
    }

    // GET /api/events/12
    [HttpGet("{id:int}")]
    public async Task<IActionResult> GetEvent(int id)
    {
        if (id <= 0)
            return NotFound(new { message = "Event not found." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_GetEventDetails", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@EventID", SqlDbType.Int).Value = id;

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        var eventRow = await RowReader.ReadFirstAsync(reader);

        if (eventRow == null)
            return NotFound(new { message = "Event not found." });

        return Ok(eventRow);
    }

    // GET /api/events/12/performers
    [HttpGet("{id:int}/performers")]
    public async Task<IActionResult> GetPerformers(int id)
    {
        if (id <= 0)
            return NotFound(new { message = "Event not found." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_GetEventPerformers", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@EventID", SqlDbType.Int).Value = id;

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        return Ok(await RowReader.ReadAllAsync(reader));
    }
}
