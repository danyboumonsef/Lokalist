namespace EventApi.Requests;

// Body of POST /api/users/sign-in: { "email": "alex@example.com", "password": "..." }
public record SignInRequest(string Email, string Password);
