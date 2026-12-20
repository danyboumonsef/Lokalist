namespace EventApi.Requests;

// Body of PUT /api/events/{id} (sp_UpdateEvent).
// RowVer is the version of the row the edit form loaded. It arrives as text ("AAAAAAAAB9E=", base64)
// and ASP.NET turns it back into the 8 bytes of the ROWVERSION. The procedure only updates the row
// if its RowVer is still this value (optimistic concurrency).
public record UpdateEventRequest(
    int OwnerId,
    int CategoryId,
    string Title,
    string? Description,
    DateTime StartTime,
    DateTime EndTime,
    int Capacity,
    byte[]? RowVer);
