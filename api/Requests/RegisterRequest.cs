namespace EventApi.Requests;

// Body of POST /api/users/register: { "username": "alex", "email": "alex@example.com", "password": "..." }
public record RegisterRequest(string Username, string Email, string Password);
