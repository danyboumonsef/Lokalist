namespace EventApi.Requests;

// Body of the owner actions that only need to know who is asking: { "ownerId": 2 }
// Used by: pay the listing fee, cancel an event, feature an event.
// The procedure compares OwnerId with the venue's real owner (sp_CheckVenueOwner).
public record OwnerRequest(int OwnerId);
