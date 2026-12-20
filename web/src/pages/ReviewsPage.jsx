import { useEffect, useState } from "react";
import { addReview, getReviewableEvents } from "../api.js";
import EmptyState from "../components/EmptyState.jsx";
import SparkBurst from "../components/SparkBurst.jsx";
import SparksInput from "../components/SparksInput.jsx";
import { formatDay } from "../format.js";

// Events I attended and have not reviewed yet (sp_GetReviewableEvents), and the review form (sp_AddReview).
// A review is four scores, one per aspect: two about the event, two about the venue.
export default function ReviewsPage({ user, showToast }) {
  const [events, setEvents] = useState(null); // null = still loading
  const [selected, setSelected] = useState(null); // the event being reviewed
  const [atmosphereScore, setAtmosphereScore] = useState(0); // 0 = not picked yet
  const [performanceScore, setPerformanceScore] = useState(0);
  const [serviceScore, setServiceScore] = useState(0);
  const [locationScore, setLocationScore] = useState(0);
  const [comment, setComment] = useState("");
  const [isBusy, setIsBusy] = useState(false);
  const [showBurst, setShowBurst] = useState(false);

  function load() {
    return getReviewableEvents(user.userId)
      .then(setEvents)
      .catch((problem) => showToast("error", problem.message));
  }

  useEffect(() => {
    load();
  }, []);

  function selectEvent(event) {
    setSelected(event);
    setAtmosphereScore(0);
    setPerformanceScore(0);
    setServiceScore(0);
    setLocationScore(0);
    setComment("");
    setShowBurst(false);
  }

  const allScoresPicked = atmosphereScore > 0 && performanceScore > 0 && serviceScore > 0 && locationScore > 0;

  async function handleSubmit(submitEvent) {
    submitEvent.preventDefault();
    setIsBusy(true);
    try {
      await addReview({
        userId: user.userId,
        eventId: selected.eventId,
        comment: comment.trim(),
        atmosphereScore,
        performanceScore,
        serviceScore,
        locationScore,
      });
      showToast("success", "Thanks for your review!");
      setShowBurst(true);
      setSelected(null);
      await load();
    } catch (problem) {
      showToast("error", problem.message);
    }
    setIsBusy(false);
  }

  if (events === null) {
    return <div className="skeleton" style={{ height: 300 }} />;
  }

  return (
    <>
      <div className="page-head">
        <span className="eyebrow">Only events you attended</span>
        <h1 className="neon-text">Reviews</h1>
      </div>

      {events.length === 0 ? (
        <div style={{ position: "relative" }}>
          <EmptyState
            picture="activity_ended"
            title="Nothing to review"
            text="An event shows here after it ends, if you had a reservation for it."
          />
          {showBurst && <SparkBurst />}
        </div>
      ) : (
        <div className="two-columns">
          <div className="list">
            {events.map((event, index) => (
              <button
                key={event.eventId}
                className={`list-row clickable rise ${selected?.eventId === event.eventId ? "selected" : ""}`}
                style={{ "--i": index }}
                onClick={() => selectEvent(event)}
              >
                <div className="grow">
                  <strong>{event.title}</strong>
                  <div className="muted small">
                    {event.venueName} · {formatDay(event.endTime)}
                  </div>
                </div>
                <span className="badge outline">Review</span>
              </button>
            ))}
          </div>

          {selected === null ? (
            <div className="card padded muted" style={{ position: "relative" }}>
              Choose an event on the left to review it.
              {showBurst && <SparkBurst />}
            </div>
          ) : (
            // key: choosing another event builds a new form, so its entrance animation plays again
            <form key={selected.eventId} className="card padded stack rise" onSubmit={handleSubmit}>
              <h2>{selected.title}</h2>

              <span className="eyebrow">The event</span>
              <SparksInput label="Atmosphere" value={atmosphereScore} onChange={setAtmosphereScore} />
              <SparksInput label="Performance" value={performanceScore} onChange={setPerformanceScore} />

              <span className="eyebrow">The venue</span>
              <SparksInput label="Service" value={serviceScore} onChange={setServiceScore} />
              <SparksInput label="Location" value={locationScore} onChange={setLocationScore} />

              <label>
                Comment (optional)
                <textarea maxLength={1000} value={comment} onChange={(event) => setComment(event.target.value)} />
              </label>

              <button className="btn" disabled={!allScoresPicked || isBusy}>
                {isBusy ? "Sending..." : "Send review"}
              </button>
              {!allScoresPicked && <p className="muted small">Pick a score for all four.</p>}
            </form>
          )}
        </div>
      )}
    </>
  );
}
