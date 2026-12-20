using EventApi;
using Microsoft.AspNetCore.Mvc;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddControllers(options =>
{
    // Every error thrown while a controller runs goes through SqlErrorFilter (SqlErrorFilter.cs).
    // It turns THROW 50xxx from a stored procedure into 400/403/404/409 with the procedure's message,
    // and anything else into 500 without details.
    options.Filters.Add<SqlErrorFilter>();
})
.ConfigureApiBehaviorOptions(options =>
{
    // When a value cannot even be read (text where a number is expected, a missing body, a broken date),
    // ASP.NET answers 400 by itself before the controller runs. This makes that answer use the same
    // shape as every other error, { "message": "..." }, so the React app can show it.
    options.InvalidModelStateResponseFactory = context =>
        new BadRequestObjectResult(new { message = "Some values are missing or not in the right format." });
});

// A browser blocks calls from one origin (the React app on port 3000) to another (this API on port 5000)
// unless the API allows that origin. Only the React app is allowed, not every site.
// The list is Cors:AllowedOrigins in appsettings.json (http://localhost:3000); a deployed API sets its own,
// e.g. with the environment variable Cors__AllowedOrigins__0=https://your-site.example.
string[] allowedOrigins = builder.Configuration.GetSection("Cors:AllowedOrigins").Get<string[]>()
                          ?? ["http://localhost:3000"];
builder.Services.AddCors(options =>
{
    options.AddPolicy("ReactApp", policy =>
        policy.WithOrigins(allowedOrigins)
              .AllowAnyHeader()
              .AllowAnyMethod());
});

var app = builder.Build();

app.UseCors("ReactApp");
app.MapControllers();

app.Run();
