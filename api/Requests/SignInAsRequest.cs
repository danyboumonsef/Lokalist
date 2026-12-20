namespace EventApi.Requests;

// Body of POST /api/users/sign-in-as: { "email": "owner1@example.com" }
// Only for accounts with no password (generated demo accounts, business and admin accounts).
public record SignInAsRequest(string Email);
