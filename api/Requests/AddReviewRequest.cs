namespace EventApi.Requests;

// Body of POST /api/reviews. One score from 1 to 5 for each of the four review aspects.
public record AddReviewRequest(
    int UserId,
    int EventId,
    string? Comment,
    int AtmosphereScore,
    int PerformanceScore,
    int ServiceScore,
    int LocationScore);
