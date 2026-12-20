using System.Data;
using EventApi.Requests;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;

namespace EventApi.Controllers;

// Reviews: reading a venue's reviews, which events a visitor may review, and saving a review with its four scores.
[ApiController]
[Route("api/reviews")]
public class ReviewsController : ControllerBase
{
    private readonly string _connectionString;

    public ReviewsController(IConfiguration config)
    {
        _connectionString = config.GetConnectionString("EventApp") ?? "";
    }

    // GET /api/reviews/venue/7
    // Open to everyone, guests too: no userId needed.
    [HttpGet("venue/{venueId:int}")]
    public async Task<IActionResult> GetVenueReviews(int venueId)
    {
        if (venueId <= 0)
            return NotFound(new { message = "Venue not found." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_GetVenueReviews", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@VenueID", SqlDbType.Int).Value = venueId;

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        return Ok(await RowReader.ReadAllAsync(reader));
    }

    // GET /api/reviews/reviewable?userId=52
    [HttpGet("reviewable")]
    public async Task<IActionResult> GetReviewable([FromQuery] int userId)
    {
        if (userId <= 0)
            return BadRequest(new { message = "Sign in first." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_GetReviewableEvents", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@UserID", SqlDbType.Int).Value = userId;

        await conn.OpenAsync();
        using var reader = await cmd.ExecuteReaderAsync();
        return Ok(await RowReader.ReadAllAsync(reader));
    }

    // POST /api/reviews
    // sp_AddReview saves the review and its four scores in one transaction; the trigger on ReviewScores
    // then updates the venue's AvgRating inside that same transaction.
    [HttpPost]
    public async Task<IActionResult> AddReview([FromBody] AddReviewRequest request)
    {
        if (request.UserId <= 0)
            return BadRequest(new { message = "Sign in first." });
        if (request.EventId <= 0)
            return NotFound(new { message = "Event not found." });
        if (!IsScore(request.AtmosphereScore) || !IsScore(request.PerformanceScore) ||
            !IsScore(request.ServiceScore) || !IsScore(request.LocationScore))
            return BadRequest(new { message = "Each score must be between 1 and 5." });
        if (request.Comment != null && request.Comment.Length > 1000)
            return BadRequest(new { message = "The comment can be 1000 characters at most." });

        using var conn = new SqlConnection(_connectionString);
        using var cmd = new SqlCommand("dbo.sp_AddReview", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.Parameters.Add("@UserID", SqlDbType.Int).Value = request.UserId;
        cmd.Parameters.Add("@EventID", SqlDbType.Int).Value = request.EventId;
        // An empty comment is stored as NULL ("no comment")
        cmd.Parameters.Add("@Comment", SqlDbType.NVarChar, 1000).Value =
            string.IsNullOrWhiteSpace(request.Comment) ? DBNull.Value : request.Comment.Trim();
        cmd.Parameters.Add("@AtmosphereScore", SqlDbType.Int).Value = request.AtmosphereScore;
        cmd.Parameters.Add("@PerformanceScore", SqlDbType.Int).Value = request.PerformanceScore;
        cmd.Parameters.Add("@ServiceScore", SqlDbType.Int).Value = request.ServiceScore;
        cmd.Parameters.Add("@LocationScore", SqlDbType.Int).Value = request.LocationScore;

        await conn.OpenAsync();
        // The procedure ends with SELECT @ReviewID AS ReviewID: one value, so ExecuteScalar
        int reviewId = Convert.ToInt32(await cmd.ExecuteScalarAsync());
        return Ok(new { reviewId });
    }

    private static bool IsScore(int score)
    {
        return score >= 1 && score <= 5;
    }
}
