import { useEffect, useState } from "react";
import { getRevenueReport, getTopVenues } from "../api.js";
import Spark from "../components/Spark.jsx";
import { formatMoney, formatMonth } from "../format.js";

// The names shown for the three values of Payments.PaymentType
const STREAM_NAMES = {
  ListingFee: "Listing fees",
  FeaturedEvent: "Featured events",
  HostingFee: "Hosting fees",
};

// The admin page: two reports, both computed by the database with window functions.
//   Revenue per month and stream with a running total (sp_RevenueReport, SUM() OVER)
//   The best-rated venues of each category (sp_TopVenuesByCategory, DENSE_RANK and ROW_NUMBER)
// The page only draws the rows it receives; it does no arithmetic on them except the bar widths.
export default function AdminPage() {
  const [revenue, setRevenue] = useState(null); // null = still loading
  const [topVenues, setTopVenues] = useState(null);
  const [topN, setTopN] = useState(3);
  const [error, setError] = useState("");

  useEffect(() => {
    getRevenueReport()
      .then(setRevenue)
      .catch((problem) => setError(problem.message));
  }, []);

  // Runs again when "Top 3" is changed to another number
  useEffect(() => {
    setTopVenues(null);
    getTopVenues(topN)
      .then(setTopVenues)
      .catch((problem) => setError(problem.message));
  }, [topN]);

  if (error) {
    return <p>{error}</p>;
  }

  if (revenue === null) {
    return <div className="skeleton" style={{ height: 300 }} />;
  }

  // The rows arrive sorted by stream, then month. Collect the names of the streams and of the categories,
  // each once, in the order they arrive (a Set keeps one copy of each value).
  const streams = [...new Set(revenue.map((row) => row.paymentType))];
  const categoryNames = [...new Set((topVenues ?? []).map((row) => row.categoryName))];

  return (
    <>
      <div className="page-head">
        <span className="eyebrow">Admin</span>
        <h1 className="neon-text">Revenue and rankings</h1>
      </div>

      <div className="grid" style={{ marginBottom: 32 }}>
        {streams.map((stream, streamIndex) => {
          const rows = revenue.filter((row) => row.paymentType === stream);
          const biggestMonth = Math.max(...rows.map((row) => row.monthTotal));
          const total = rows[rows.length - 1].runningTotal; // the last running total is the total so far

          return (
            <div key={stream} className="card padded stack rise" style={{ "--i": streamIndex }}>
              <span className="eyebrow">{STREAM_NAMES[stream] ?? stream}</span>
              <h2 style={{ fontSize: 28 }}>{formatMoney(total)}</h2>

              {rows.map((row, rowIndex) => (
                <div key={row.revenueMonth} className="stack" style={{ gap: 4 }}>
                  <div className="row spread">
                    <span>
                      {formatMonth(row.revenueMonth)} <span className="muted small">· {row.paymentCount} payments</span>
                    </span>
                    <strong>{formatMoney(row.monthTotal)}</strong>
                  </div>
                  {/* The longest bar is the stream's best month */}
                  <div className="bar" style={{ width: `${(row.monthTotal / biggestMonth) * 100}%`, "--i": rowIndex }} />
                  <span className="muted small">Running total: {formatMoney(row.runningTotal)}</span>
                </div>
              ))}
            </div>
          );
        })}
      </div>

      <div className="row spread" style={{ marginBottom: 16 }}>
        <h2>Best-rated venues by category</h2>
        <label style={{ flexDirection: "row", alignItems: "center" }}>
          Show the top
          <select style={{ width: "auto" }} value={topN} onChange={(event) => setTopN(Number(event.target.value))}>
            {[1, 2, 3, 5, 10].map((number) => (
              <option key={number} value={number}>
                {number}
              </option>
            ))}
          </select>
        </label>
      </div>

      {topVenues === null ? (
        <div className="skeleton" style={{ height: 200 }} />
      ) : (
        <div className="grid">
          {categoryNames.map((categoryName, categoryIndex) => (
            <div key={categoryName} className="card padded stack rise" style={{ "--i": categoryIndex }}>
              <span className="eyebrow">{categoryName}</span>
              {topVenues
                .filter((row) => row.categoryName === categoryName)
                .map((row) => (
                  <div key={row.venueId} className="row" style={{ flexWrap: "nowrap" }}>
                    {/* ratingRank comes from DENSE_RANK: two venues with the same rating share a rank */}
                    <span className={`rank ${row.ratingRank === 1 ? "first" : ""}`}>{row.ratingRank}</span>
                    <span style={{ flex: 1 }}>{row.venueName}</span>
                    <span className="rating">
                      <Spark /> {row.avgRating.toFixed(1)}
                    </span>
                  </div>
                ))}
            </div>
          ))}
        </div>
      )}
    </>
  );
}
