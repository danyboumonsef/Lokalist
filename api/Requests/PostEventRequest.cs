namespace EventApi.Requests;

// Body of POST /api/events (sp_PostEvent).
// The times arrive as "2026-11-25T20:00" from the form and are read as DateTime.
public record PostEventRequest(
    int OwnerId,
    int VenueId,
    int CategoryId,
    string Title,
    string? Description,
    DateTime StartTime,
    DateTime EndTime,
    int Capacity);
