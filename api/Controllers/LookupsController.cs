using System.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;

namespace EventApi.Controllers;

// The short lists the pages show in dropdowns.
[ApiController]
[Route("api")]
public class LookupsController : ControllerBase
{
    private readonly string _connectionString;

    public LookupsController(IConfiguration config)
    {
        // From local configuration (appsettings.Development.json, User Secrets or an environment variable; see the
        // README). Never from a committed file.
        _connectionString = config.GetConnectionString("EventApp") ?? "";
    }

    // GET /api/areas
    [HttpGet("areas")]
    public async Task<IActionResult> GetAreas()
    {
        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_GetAreas", conn);
        cmd.CommandType = CommandType.StoredProcedure;

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        return Ok(await RowReader.ReadAllAsync(reader));
    }

    // GET /api/categories
    [HttpGet("categories")]
    public async Task<IActionResult> GetCategories()
    {
        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_GetCategories", conn);
        cmd.CommandType = CommandType.StoredProcedure;

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        return Ok(await RowReader.ReadAllAsync(reader));
    }

    // GET /api/performers
    [HttpGet("performers")]
    public async Task<IActionResult> GetPerformers()
    {
        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_GetPerformers", conn);
        cmd.CommandType = CommandType.StoredProcedure;

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        return Ok(await RowReader.ReadAllAsync(reader));
    }
}
