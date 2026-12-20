using System.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;

namespace EventApi.Controllers;

// The admin page: revenue per month with running totals, best venues per category.
[ApiController]
[Route("api/reports")]
public class ReportsController : ControllerBase
{
    private readonly string _connectionString;

    public ReportsController(IConfiguration config)
    {
        _connectionString = config.GetConnectionString("EventApp") ?? "";
    }

    // GET /api/reports/revenue     (SUM() OVER for the running total)
    [HttpGet("revenue")]
    public async Task<IActionResult> GetRevenue()
    {
        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_RevenueReport", conn);
        cmd.CommandType = CommandType.StoredProcedure;

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        return Ok(await RowReader.ReadAllAsync(reader));
    }

    // GET /api/reports/top-venues?topN=3     (DENSE_RANK and ROW_NUMBER)
    [HttpGet("top-venues")]
    public async Task<IActionResult> GetTopVenues([FromQuery] int topN = 3)
    {
        if (topN < 1 || topN > 50)
            return BadRequest(new { message = "Top N must be between 1 and 50." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_TopVenuesByCategory", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@TopN", SqlDbType.Int).Value = topN;

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        return Ok(await RowReader.ReadAllAsync(reader));
    }
}
