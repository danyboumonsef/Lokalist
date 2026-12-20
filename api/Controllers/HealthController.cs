using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;

namespace EventApi.Controllers;

// Setup check: proves the API can reach SQL Server with the configured connection string.
[ApiController]
[Route("api/health")]
public class HealthController : ControllerBase
{
    private readonly IConfiguration _config;

    public HealthController(IConfiguration config)
    {
        _config = config;
    }

    [HttpGet]
    public async Task<IActionResult> Get()
    {
        string? connectionString = _config.GetConnectionString("EventApp");
        if (string.IsNullOrEmpty(connectionString))
        {
            return StatusCode(503, new { api = "ok", database = "connection string not set (see README)" });
        }

        try
        {
            // using closes the connection when the method ends, even if an error is thrown
            using var conn = new SqlConnection(connectionString);
            await conn.OpenAsync();
            return Ok(new { api = "ok", database = conn.Database });
        }
        catch (SqlException)
        {
            // The real error stays on the server; the browser only learns that it failed
            return StatusCode(503, new { api = "ok", database = "unreachable" });
        }
    }
}
