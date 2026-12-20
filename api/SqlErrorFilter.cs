using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.Data.SqlClient;

namespace EventApi;

// Runs when a controller action throws. Registered once in Program.cs, so no controller needs a try/catch.
//
// The stored procedures report a broken business rule with THROW 50xxx, 'message'. ADO.NET turns that into
// a SqlException whose Number is 50xxx and whose Message is the text. The hundreds digit says what kind of
// problem it is (the full list is at the top of database/05_procedures_write.sql):
//
//     500xx  wrong input              -> 400 Bad Request
//     501xx  something does not exist -> 404 Not Found
//     502xx  not allowed              -> 403 Forbidden
//     503xx  conflict with the data   -> 409 Conflict  (event full, already cancelled, stale RowVer...)
//     504xx  sign-in failed           -> 401 Unauthorized (wrong email or password)
//
// The message was written for the user, so it is sent as it is: { "message": "The event is full." }.
// Any other error (a bug, the server is down...) becomes 500 with a general message. The real error is
// written to the API's log only, so the browser never sees table names, SQL text or stack traces.
public class SqlErrorFilter : IExceptionFilter
{
    private readonly ILogger<SqlErrorFilter> _logger;

    public SqlErrorFilter(ILogger<SqlErrorFilter> logger)
    {
        _logger = logger;
    }

    public void OnException(ExceptionContext context)
    {
        int status = 500;
        string message = "Something went wrong on the server.";

        if (context.Exception is SqlException sqlError)
        {
            int number = sqlError.Number;

            if (number >= 50000 && number <= 50099)
                status = 400;
            else if (number >= 50100 && number <= 50199)
                status = 404;
            else if (number >= 50200 && number <= 50299)
                status = 403;
            else if (number >= 50300 && number <= 50399)
                status = 409;
            else if (number >= 50400 && number <= 50499)
                status = 401;
            else if (number == 1205)
            {
                // 1205 = this transaction was chosen as a deadlock victim and rolled back.
                // Nothing was saved, so trying again is safe.
                status = 409;
                message = "Another user was changing the same data. Please try again.";
            }

            if (number >= 50000 && number <= 50499)
                message = sqlError.Message;
        }

        if (status == 500)
            _logger.LogError(context.Exception, "Request failed");

        context.Result = new ObjectResult(new { message }) { StatusCode = status };
        context.ExceptionHandled = true;
    }
}
