import { useEffect, useState } from "react";
import { getAreas, getCategories, getEventsToday, searchEvents } from "../api.js";
import EmptyState from "../components/EmptyState.jsx";
import EventCard from "../components/EventCard.jsx";

// The home page: today's events in one area (sp_GetEventsToday), a category filter,
// and the search box (sp_SearchEvents, full-text).
export default function TodayPage() {
  const [areas, setAreas] = useState([]);
  const [categories, setCategories] = useState([]);

  // The area is remembered between visits. Number(null) is 0, and 0 || 1 gives area 1 the first time.
  const [areaId, setAreaId] = useState(Number(localStorage.getItem("areaId")) || 1);
  const [categoryId, setCategoryId] = useState(null); // null = all categories

  const [typedText, setTypedText] = useState(""); // what is in the search box right now
  const [searchText, setSearchText] = useState(""); // what was last searched for ("" = show today)

  const [events, setEvents] = useState(null); // null = still loading
  const [error, setError] = useState("");
  const [reloadCount, setReloadCount] = useState(0); // "Try again" adds 1, which runs the effect below again

  // Runs once: fill the two lists.
  useEffect(() => {
    getAreas().then(setAreas).catch(() => {});
    getCategories().then(setCategories).catch(() => {});
  }, []);

  // Runs when the area, the category or the search changes: load the events again.
  useEffect(() => {
    // If the user changes the filter again before this answer arrives, this answer is old.
    // React runs the returned function first, which sets isOld, and the old answer is ignored.
    let isOld = false;

    setEvents(null);
    setError("");

    const loading = searchText ? searchEvents(searchText) : getEventsToday(areaId, categoryId);
    loading
      .then((rows) => {
        if (!isOld) setEvents(rows);
      })
      .catch((problem) => {
        if (!isOld) setError(problem.message);
      });

    return () => {
      isOld = true;
    };
  }, [areaId, categoryId, searchText, reloadCount]);

  function handleAreaChange(event) {
    const newAreaId = Number(event.target.value);
    localStorage.setItem("areaId", newAreaId);
    setAreaId(newAreaId);
  }

  function handleSearch(event) {
    event.preventDefault();
    setSearchText(typedText.trim());
  }

  function clearSearch() {
    setTypedText("");
    setSearchText("");
  }

  return (
    <>
      <div className="page-head">
        <span className="eyebrow">Find what's happening near you</span>
        <h1>
          <span className="neon-text">Tonight in</span>{" "}
          <select className="area-select" value={areaId} onChange={handleAreaChange} aria-label="Area">
            {areas.map((area) => (
              <option key={area.areaId} value={area.areaId}>
                {area.name}
              </option>
            ))}
          </select>
        </h1>
      </div>

      <div className="stack" style={{ gap: 16, marginBottom: 28 }}>
        {/* The text goes to the procedure as a parameter, exactly as typed. Typing ' OR 1=1 -- here
            just searches for those words. maxLength matches the parameter: NVARCHAR(100). */}
        <form className="search" onSubmit={handleSearch}>
          <svg viewBox="0 0 24 24" fill="none" strokeWidth="2.5" strokeLinecap="round" aria-hidden="true">
            <circle cx="10.5" cy="10.5" r="6.5" />
            <path d="M15.5 15.5L21 21" />
          </svg>
          <input
            type="search"
            maxLength={100}
            placeholder="Search events, venues, performers: jazz, trivia, DJ Rami..."
            aria-label="Search"
            value={typedText}
            onChange={(event) => setTypedText(event.target.value)}
          />
          <button className="btn">Search</button>
        </form>

        {/* The category filter belongs to today's list; the search looks in every category */}
        {!searchText && (
          <div className="chips">
            <button className={`chip ${categoryId === null ? "selected" : ""}`} onClick={() => setCategoryId(null)}>
              All
            </button>
            {categories.map((category) => (
              <button
                key={category.categoryId}
                className={`chip ${categoryId === category.categoryId ? "selected" : ""}`}
                onClick={() => setCategoryId(category.categoryId)}
              >
                {category.name}
              </button>
            ))}
          </div>
        )}

        {searchText && (
          <div className="row">
            <h2>Upcoming events matching "{searchText}"</h2>
            <button className="btn ghost small" onClick={clearSearch}>
              Back to today
            </button>
          </div>
        )}
      </div>

      {/* One of four things is shown: an error, the loading placeholders, "nothing found", or the cards */}
      {error ? (
        <EmptyState picture="error_offline" title="Something went wrong" text={error}>
          <button className="btn" onClick={() => setReloadCount(reloadCount + 1)}>
            Try again
          </button>
        </EmptyState>
      ) : events === null ? (
        <div className="grid">
          {[0, 1, 2, 3, 4, 5].map((number) => (
            <div key={number} className="skeleton card-shape" />
          ))}
        </div>
      ) : events.length === 0 && searchText ? (
        <EmptyState picture="no_results" title="No results" text={`No upcoming event matches "${searchText}".`} />
      ) : events.length === 0 ? (
        <EmptyState picture="empty_nearby" title="Nothing posted here today" text="Try another area or another category." />
      ) : (
        <div className="grid">
          {events.map((event, index) => (
            <EventCard key={event.eventId} event={event} index={index} />
          ))}
        </div>
      )}
    </>
  );
}
