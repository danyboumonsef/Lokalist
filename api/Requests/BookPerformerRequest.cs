namespace EventApi.Requests;

// Body of POST /api/events/{id}/performers (sp_BookPerformer): { "ownerId": 2, "performerId": 5, "hostingFee": 80 }
public record BookPerformerRequest(int OwnerId, int PerformerId, decimal HostingFee);
