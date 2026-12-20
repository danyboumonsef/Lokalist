namespace EventApi.Requests;

// Body of POST /api/reservations: { "userId": 52, "eventId": 7 }
public record ReserveSpotRequest(int UserId, int EventId);
