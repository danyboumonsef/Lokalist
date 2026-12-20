import { useEffect, useState } from "react";
import { rememberThisPage } from "../account.js";
import { getEvent, getEventPerformers, getVenueReviews, reserveSpot } from "../api.js";
import EmptyState from "../components/EmptyState.jsx";
import EventPhoto from "../components/EventPhoto.jsx";
import SparkBurst from "../components/SparkBurst.jsx";
import Spark from "../components/Spark.jsx";
import { formatDay, formatTime } from "../format.js";

// One event: details (sp_GetEventDetails), performers (sp_GetEventPerformers),
// the venue's newest reviews (sp_GetVenueReviews)
// and the Reserve button (sp_ReserveSpot, the transaction that never overbooks).
export default function EventPage({ eventId, user, showToast }) {
  const [event, setEvent] = useState(null);
  const [performers, setPerformers] = useState([]);
  const [reviews, setReviews] = useState([]);
  const [error, setError] = useState("");
  const [isBusy, setIsBusy] = useState(false);
  const [justReserved, setJustReserved] = useState(false);

  // Both requests are sent together; Promise.all waits until both have answered.
  function load() {
    return Promise.all([getEvent(eventId), getEventPerformers(eventId)])
      .then(([eventRow, performerRows]) => {
        setEvent(eventRow);
        setPerformers(performerRows);
      })
      .catch((problem) => setError(problem.message));
  }

  useEffect(() => {
    load();
  }, [eventId]);

  // The reviews need the venue, which is only known once the event has loaded.
  // Kept apart from load(): reserving re-reads the places left, not the reviews,
  // and a problem with the reviews does not hide the event.
  const venueId = event?.venueId;
  useEffect(() => {
    if (venueId) {
      getVenueReviews(venueId)
        .then(setReviews)
        .catch(() => setReviews([]));
    }
  }, [venueId]);

  async function handleReserve() {
    setIsBusy(true);
    try {
      await reserveSpot(user.userId, eventId);
      setJustReserved(true);
      showToast("success", "Reserved. See you there!");
    } catch (problem) {
      // The procedure's own message: "The event is full.", "You already have a reservation for this event."...
      showToast("error", problem.message);
    }
    // Success or not, read the event again: the number of places may have changed
    // (after "The event is full", the page must stop showing a place that someone else just took).
    await load();
    setIsBusy(false);
  }

  if (error) {
    return (
      <EmptyState picture="activity_ended" title="This event is not available" text={error}>
        <a className="btn" href="#/">Back to today</a>
      </EmptyState>
    );
  }

  if (event === null) {
    return <div className="skeleton" style={{ height: 420 }} />;
  }

  const hasStarted = new Date(event.startTime) <= new Date();
  const isCancelled = event.status === "Cancelled";
  const isFull = event.placesLeft <= 0;
  const percentFull = Math.round((event.reservedCount / event.capacity) * 100);

  // Why the button is switched off, if it is. The procedure checks all of this again:
  // the page can be out of date (another tab), the database cannot.
  let blockedReason = "";
  if (isCancelled) blockedReason = "This event was cancelled.";
  else if (hasStarted) blockedReason = "This event has already started.";
  else if (isFull) blockedReason = "This event is full.";

  // Any account can reserve (visitor, business or admin: the database does not limit it by role).
  // A guest gets a "Sign in to reserve" button that brings them back here.
  // An owner looking at one of its own events also gets a link to manage it.
  const isMyEvent = user?.role === "Owner" && event.ownerId === user.userId;

  return (
    <div className="stack" style={{ gap: 24 }}>
      <a href="#/" className="small">← Today's events</a>

      <div className="event-hero rise">
        <div className="banner">
          <EventPhoto event={event} />
        </div>
        <div className="event-hero-text">
          <div className="row">
            <span className="eyebrow">{event.categoryName}</span>
            {isCancelled && <span className="badge outline">Cancelled</span>}
            {event.featuredUntil && new Date(event.featuredUntil) > new Date() && <span className="badge cyan">Featured</span>}
          </div>
          <h1>{event.title}</h1>
        </div>
      </div>

      <div className="two-columns">
        <div className="stack" style={{ gap: 18 }}>
          <div className="card padded rise" style={{ "--i": 1 }}>
            <dl className="facts">
              <dt>When</dt>
              <dd>
                {formatDay(event.startTime)}, {formatTime(event.startTime)} – {formatTime(event.endTime)}
              </dd>
              <dt>Where</dt>
              <dd>
                {event.venueName}
                {event.avgRating != null && (
                  <span className="rating" style={{ marginLeft: 10 }}>
                    <Spark /> {event.avgRating.toFixed(1)}
                  </span>
                )}
                <div className="muted small">
                  {event.address}, {event.areaName}
                </div>
              </dd>
            </dl>
            {/* React writes text as text: a description containing <script> is shown, never run */}
            {event.description && <p style={{ marginTop: 16 }}>{event.description}</p>}
          </div>

          {performers.length > 0 && (
            <div className="card padded rise stack" style={{ "--i": 2 }}>
              <h2>On stage</h2>
              {performers.map((performer) => (
                <div key={performer.performerId} className="row">
                  <span className="avatar">{performer.name[0]}</span>
                  <span>{performer.name}</span>
                  <span className="badge">{performer.performanceType}</span>
                </div>
              ))}
            </div>
          )}

          {/* Reviews of the venue from all of its events. The newest 10; a review shows the event it was for. */}
          <div className="card padded rise stack" style={{ "--i": 2 }}>
            <h2>What people said about {event.venueName}</h2>
            {reviews.length === 0 && <p className="muted small">No reviews yet.</p>}
            {reviews.map((review) => (
              <div key={review.reviewId} className="stack review" style={{ gap: 6 }}>
                <div className="row">
                  <span className="avatar">{review.username[0]}</span>
                  <strong>{review.username}</strong>
                  <span className="muted small">
                    {formatDay(review.createdAt)} · <a href={`#/event/${review.eventId}`}>{review.eventTitle}</a>
                  </span>
                </div>
                <div className="row small">
                  <span className="badge outline">Atmosphere {review.atmosphereScore}</span>
                  <span className="badge outline">Performance {review.performanceScore}</span>
                  <span className="badge outline">Service {review.serviceScore}</span>
                  <span className="badge outline">Location {review.locationScore}</span>
                </div>
                {/* Text, never HTML: a comment containing <script> is shown, not run */}
                {review.comment && <p>{review.comment}</p>}
              </div>
            ))}
          </div>
        </div>

        <div className="card padded rise stack reserve-box" style={{ "--i": 3 }}>
          <div className="row spread">
            <h2>{isFull ? "Full" : `${event.placesLeft} places left`}</h2>
            <span className="muted small">
              {event.reservedCount} of {event.capacity} reserved
            </span>
          </div>

          <div className="meter">
            <span style={{ width: `${percentFull}%` }} />
          </div>

          {user && (
            <button className="btn big" disabled={blockedReason !== "" || isBusy} onClick={handleReserve}>
              {isBusy ? "Reserving..." : "Reserve my place"}
            </button>
          )}
          {!user && !blockedReason && (
            <a className="btn big" href="#/sign-in" onClick={rememberThisPage}>
              Sign in to reserve
            </a>
          )}

          {blockedReason && <p className="muted small">{blockedReason}</p>}
          {isMyEvent && (
            <p className="small">
              This is your event. <a href="#/owner">Manage it in My venues</a>
            </p>
          )}
          {justReserved && (
            <p className="small">
              You're in. <a href="#/reservations">See my reservations</a>
            </p>
          )}
          <p className="muted small">Reserving is free. You can cancel until the event starts.</p>

          {justReserved && <SparkBurst />}
        </div>
      </div>
    </div>
  );
}
