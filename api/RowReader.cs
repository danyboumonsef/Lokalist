using Microsoft.Data.SqlClient;

namespace EventApi;

// Turns the rows a stored procedure returns into objects ASP.NET can send as JSON.
//
// Each row becomes one dictionary: column name -> value. So whatever columns a procedure SELECTs are
// exactly what the browser receives. Adding a column to a procedure's SELECT adds it to the JSON, with
// no C# change.
//
// Column names are written the JavaScript way:  EventID -> eventId,  PlacesLeft -> placesLeft.
public static class RowReader
{
    // All rows, for lists
    public static async Task<List<Dictionary<string, object?>>> ReadAllAsync(SqlDataReader reader)
    {
        var rows = new List<Dictionary<string, object?>>();

        while (await reader.ReadAsync())
        {
            rows.Add(ReadCurrentRow(reader));
        }

        return rows;
    }

    // The first row, or null when the procedure returned none (for example an unknown id)
    public static async Task<Dictionary<string, object?>?> ReadFirstAsync(SqlDataReader reader)
    {
        if (await reader.ReadAsync())
        {
            return ReadCurrentRow(reader);
        }

        return null;
    }

    private static Dictionary<string, object?> ReadCurrentRow(SqlDataReader reader)
    {
        var row = new Dictionary<string, object?>();

        for (int i = 0; i < reader.FieldCount; i++)
        {
            // SQL NULL arrives as DBNull.Value; JSON needs null
            object? value = reader.IsDBNull(i) ? null : reader.GetValue(i);
            row[ToJsonName(reader.GetName(i))] = value;
        }

        return row;
    }

    // EventID -> eventId: first letter in lower case, and a final "ID" written "Id"
    private static string ToJsonName(string columnName)
    {
        string name = char.ToLowerInvariant(columnName[0]) + columnName.Substring(1);

        if (name.EndsWith("ID"))
        {
            name = name.Substring(0, name.Length - 2) + "Id";
        }

        return name;
    }
}
