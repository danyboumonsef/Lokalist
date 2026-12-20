using System.Data;
using EventApi.Requests;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;

namespace EventApi.Controllers;

// An owner's venues: list them, list a venue's events, pay the monthly listing fee.
[ApiController]
[Route("api/venues")]
public class VenuesController : ControllerBase
{
    private readonly string _connectionString;

    public VenuesController(IConfiguration config)
    {
        _connectionString = config.GetConnectionString("EventApp") ?? "";
    }

    // GET /api/venues?ownerId=2
    [HttpGet]
    public async Task<IActionResult> GetOwnerVenues([FromQuery] int ownerId)
    {
        if (ownerId <= 0)
            return BadRequest(new { message = "Owner is required." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_GetOwnerVenues", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@OwnerID", SqlDbType.Int).Value = ownerId;

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        return Ok(await RowReader.ReadAllAsync(reader));
    }

    // GET /api/venues/1/events?ownerId=2
    [HttpGet("{id:int}/events")]
    public async Task<IActionResult> GetVenueEvents(int id, [FromQuery] int ownerId)
    {
        if (id <= 0)
            return NotFound(new { message = "Venue not found." });
        if (ownerId <= 0)
            return BadRequest(new { message = "Owner is required." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_GetVenueEvents", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@OwnerID", SqlDbType.Int).Value = ownerId;
        cmd.Parameters.Add("@VenueID", SqlDbType.Int).Value = id;

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        return Ok(await RowReader.ReadAllAsync(reader));
    }

    // POST /api/venues/1/listing-fee   body: { "ownerId": 2 }
    [HttpPost("{id:int}/listing-fee")]
    public async Task<IActionResult> PayListingFee(int id, [FromBody] OwnerRequest request)
    {
        if (id <= 0)
            return NotFound(new { message = "Venue not found." });
        if (request.OwnerId <= 0)
            return BadRequest(new { message = "Owner is required." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_PayListingFee", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@OwnerID", SqlDbType.Int).Value = request.OwnerId;
        cmd.Parameters.Add("@VenueID", SqlDbType.Int).Value = id;

        await conn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
        return NoContent();
    }
}
