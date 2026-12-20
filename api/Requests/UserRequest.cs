namespace EventApi.Requests;

// Body of the visitor actions that only need to know who is asking: { "userId": 52 }
// Used by: cancel a reservation, mark notifications as read.
public record UserRequest(int UserId);
