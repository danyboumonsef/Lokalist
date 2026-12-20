# Lokalist: local event discovery and reservations

Lokalist is a web app for finding what's on tonight. Venues post their events (trivia nights, live music, karaoke,
comedy, DJ sets...), visitors browse tonight's events in their area, search everything coming up, and reserve a
spot. Venue owners manage their events and bookings, and an admin sees revenue and rankings.

The project is database-first: business rules, transactions, concurrency control, search and security are enforced
in SQL Server, and the API and React app sit on top of it.

## Key features

- **Browse and search**: tonight's events by area and category, plus full-text search over events, venues and
  performers (`CONTAINS` with prefix terms, never `LIKE '%...%'`).
- **Accounts**: visitor sign-up with a salted, iterated SHA-512 password hash computed in the database; pre-made
  demo accounts for owners, visitors and the admin.
- **Reservations that never overbook**: reserving the last place from two browsers at once gives it to exactly one
  user (`UPDLOCK, HOLDLOCK` inside a transaction); at most one active reservation per user and event.
- **Venue owners**: post and edit events (optimistic concurrency with `ROWVERSION`), feature them, book
  performers (with an overlap check in a trigger), and cancel an event. Cancelling notifies every attendee in one
  all-or-nothing transaction.
- **Reviews**: one review per attended event, scored per aspect; a trigger keeps each venue's rating up to date.
- **Admin reports**: monthly revenue with running totals and top venues per category (window functions).
- **Security**: every API call is a parameterized stored procedure, and the API's SQL login can only `EXECUTE`
  procedures. It has no direct access to any table.
- **Performance**: a 300,000-row reservations table served by covering and filtered indexes (index seeks, no key
  lookups, no sorts).

## Live demo

There is a website at <DEMO_URL>. It is a **demo**, not the real code: it runs this application on sample data,
restarts every day and removes anything visitors add, so there are always upcoming events listed. The real
application is the code in this repository.

## Tech stack

| Layer | Technology |
| --- | --- |
| Database | Microsoft SQL Server 2025, T-SQL: stored procedures, functions, triggers, full-text search |
| API | C# ASP.NET Core Web API on .NET 10, ADO.NET (`Microsoft.Data.SqlClient` 7.1), no ORM |
| Web | React 19, Vite 8, plain CSS |

```
React app (http://localhost:3000)  ->  Web API (http://localhost:5000)  ->  SQL Server, database EventDiscovery
         fetch, JSON                      ADO.NET, stored procedures only        login EventApp: EXECUTE only
```

## Screenshots

<!-- Add images to docs/screenshots/ and replace the placeholders below. -->

| Tonight in an area | Event page | Business dashboard |
| --- | --- | --- |
| _screenshot coming soon_ | _screenshot coming soon_ | _screenshot coming soon_ |

Data model: [docs/data-model.png](docs/data-model.png) (source: [docs/data-model.mmd](docs/data-model.mmd)).

## Prerequisites

| Tool | Version |
| --- | --- |
| SQL Server | 2025 (tested on 2025 Developer, 17.0). 2022 should also work: the seed needs `GENERATE_SERIES`, added in 2022. Install the **Full-Text Search** feature and turn on **Mixed Mode** authentication (SQL Server and Windows Authentication). |
| sqlcmd | Any recent version (installed with SQL Server or SSMS, or `winget install sqlcmd`) |
| .NET SDK | 10.0 (tested with 10.0.403) |
| Node.js | 20.19+ or 22.12+, as required by Vite 8 (tested with Node 26.13 and npm 11.20) |

Check that full-text search is installed: `SELECT FULLTEXTSERVICEPROPERTY('IsFullTextInstalled');` must return `1`.

The commands below are for PowerShell on Windows. `(local)` is the default SQL Server instance; for a named
instance use its name instead (for example `.\SQLEXPRESS`).

## Run locally

Run every command from the repository root unless a step says otherwise.

### 1. Create the database

```powershell
cd database
sqlcmd -S "(local)" -E -C -b -i run_all.sql
cd ..
```

This builds everything in under a minute: the `EventDiscovery` database, the tables, the generated data (20,000
users, 2,000 events, 300,000 reservations) and all the programmability. Seed dates are counted from the day you run
it, so "tonight" always has events. `run_all.sql` runs these scripts in order:

| Order | Script | What it creates |
| --- | --- | --- |
| 1 | `01_create_database.sql` | The `EventDiscovery` database (skipped if it exists) |
| 2 | `02_tables.sql` | The tables, keys and constraints. **Drops existing tables first** |
| 3 | `03_seed.sql` | All the sample data |
| 4 | `04_functions.sql` | `fn_EventsToday`, `fn_HashPassword` |
| 5 | `05_procedures_read.sql` | Read procedures (lists, pages, reports) |
| 6 | `05_procedures_write.sql` | Write procedures (the transactions) and the list of error numbers |
| 7 | `06_triggers.sql` | Venue rating and performer-overlap triggers |
| 8 | `07_indexes.sql` | Performance indexes |
| 9 | `08_fulltext.sql` | Full-text catalog, full-text indexes, `sp_SearchEvents` |

Running `run_all.sql` again resets all data to a fresh seed for the current day.

### 2. Create the application login

The API connects as `EventApp`, a SQL login that may only execute the app's procedures. Choose a password that
meets the Windows password policy. It is passed through an environment variable, never stored in a file:

```powershell
$env:EventAppPassword = Read-Host "Choose a password for the EventApp SQL login"
```

```powershell
sqlcmd -S "(local)" -E -C -b -i database\09a_security_login.sql
```

```powershell
sqlcmd -S "(local)" -E -C -b -i database\09b_security_permissions.sql
```

`09a` runs once per SQL Server instance. Run `09b` again after adding a procedure.

### 3. Configure the API

Copy the example settings file (the copy is git-ignored):

```powershell
Copy-Item api\appsettings.Development.example.json api\appsettings.Development.json
```

Open `api\appsettings.Development.json` and replace `<EventApp password>` with the password from step 2. If your
SQL Server is not the default local instance, change `Server=(local)` too.

You can use .NET User Secrets instead of the file:
`dotnet user-secrets set "ConnectionStrings:EventApp" "<connection string>" --project api`. If both are set,
User Secrets take precedence.

### 4. Start the API

```powershell
cd api
dotnet run
```

The API listens on <http://localhost:5000>. Check <http://localhost:5000/api/health>: it should return
`{"api":"ok","database":"EventDiscovery"}`.

### 5. Start the web app

In a second terminal, from the repository root:

```powershell
cd web
npm install
npm run dev
```

Open <http://localhost:3000>. The footer shows `API: ok | Database: EventDiscovery` with a green dot when everything
is connected. If it says `connection string not set`, check step 3. If it says `unreachable`, check that SQL Server
uses Mixed Mode and that the password matches step 2.

The web app expects the API at `http://localhost:5000`. To use another address, copy `web\.env.example` to
`web\.env.local` and change `VITE_API_URL`.

### Accounts to try

| Email | Role | Notes |
| --- | --- | --- |
| `admin@example.com` | Admin | Revenue and ranking reports |
| `owner1@example.com` to `owner100@example.com` | Business | Each owns 2 venues |
| `visitor1@example.com` to `visitor19899@example.com` | Visitor | Each has about 15 reservations |

Generated accounts have no password: use the demo-account buttons on the sign-in page, or the business sign-in page
(email only). New visitor accounts created on the sign-up page use a real password (at least 8 characters, with a
letter and a digit) and can only sign in with it.

## Project structure

```
api/                         ASP.NET Core Web API (ADO.NET, stored procedures only)
  Controllers/               one controller per area; each action calls one stored procedure
  Requests/                  one record per request body
  Program.cs                 CORS and the error filter
  SqlErrorFilter.cs          THROW 50xxx from a procedure -> 400/401/403/404/409 with its message
  RowReader.cs               procedure rows -> JSON
  appsettings.json           committed defaults (allowed CORS origin)
  appsettings.Development.example.json   template for your local connection string
database/                    T-SQL scripts, run in order by run_all.sql (see step 1)
  tests/                     business-rule, concurrency, rollback, security and performance tests
docs/                        data model diagram (PNG + Mermaid source)
web/                         React app (Vite)
  src/api.js                 the only file that knows the API address; one function per endpoint
  src/App.jsx                routing by the #/... part of the address
  src/pages/, src/components/
  public/                    icons, illustrations and event photos (credits in public/photos/CREDITS.md)
```

## Tests

The scripts in `database/tests` run in SSMS or with `sqlcmd -S "(local)" -E -C -i <file>`:

| Script | What it shows |
| --- | --- |
| `test_business_rules.sql` | Tries to break each business rule and prints PASS when the database refuses. Leaves no trace |
| `test_accounts.sql` | Sign-up and sign-in: only a salted hash is stored; bad input and duplicates are refused. Leaves no trace |
| `test_security.sql` | As `EventApp`: procedures work, direct table access is denied (run after step 2) |
| `test_cancel_rollback.sql` | A forced failure inside `sp_CancelEvent` leaves everything unchanged |
| `test_two_editors.sql` | The second of two edits with the same `RowVer` is refused |
| `test_last_place_A/B.sql` | Two windows: two users take the last place at once; exactly one gets it |
| `test_reserve_vs_cancel_A/B.sql` | Two windows: a reservation arriving while the owner cancels is refused |
| `test_register_race_A/B.sql` | Two windows: two sign-ups with the same email at once; the second is told it is taken |
| `performance_check.sql` | Logical reads, plans and index sizes for the key queries |

You can reproduce the concurrency tests in the browser: open two tabs (each tab keeps its own signed-in user), sign
in as `visitor1@example.com` and `visitor2@example.com`, and reserve the last place of an event at the same time.

## Deployment notes

- **API settings** come from environment variables on the host (double underscore = nested setting):

  | Variable | Value |
  | --- | --- |
  | `ConnectionStrings__EventApp` | Connection string for the `EventApp` login |
  | `Cors__AllowedOrigins__0` | The web app's origin, for example `https://lokalist.example.com` |

- **Web app**: build it with the API's public address, then serve `web/dist` as static files:

  ```powershell
  cd web
  $env:VITE_API_URL = "https://api.example.com"
  npm run build
  ```

- **Database**: run `run_all.sql`, `09a_security_login.sql` and `09b_security_permissions.sql` against the hosted SQL
  Server, as in steps 1 and 2. On a managed service where you cannot create databases or logins from a script,
  create them with the provider's tools and run the remaining scripts. Full-text search must be available.
