import { useEffect, useState } from "react";
import {
  bookPerformer,
  cancelEvent,
  featureEvent,
  getCategories,
  getEvent,
  getEventAttendees,
  getOwnerVenues,
  getPerformers,
  getVenueEvents,
  payListingFee,
  postEvent,
  updateEvent,
} from "../api.js";
import EmptyState from "../components/EmptyState.jsx";
import EventForm from "../components/EventForm.jsx";
import EventPhoto from "../components/EventPhoto.jsx";
import Spark from "../components/Spark.jsx";
import { formatDateTime, formatWhen } from "../format.js";

// The owner's page: my venues, and for the chosen venue its events with every owner action.
// Each button calls one procedure. The procedures check the owner and the listing fee themselves
// (sp_CheckVenueOwner, sp_CheckListingFeePaid), so a refused action comes back as a message, shown as a toast.
export default function OwnerPage({ user, showToast }) {
  const [venues, setVenues] = useState(null); // null = still loading
  const [venueId, setVenueId] = useState(null); // the venue whose events are shown
  const [events, setEvents] = useState(null);
  const [categories, setCategories] = useState([]);
  const [performers, setPerformers] = useState([]);

  const [isPosting, setIsPosting] = useState(false); // is the "new event" form open?
  const [openPanel, setOpenPanel] = useState(null); // the box open under one event: { eventId, kind }
  const [eventToEdit, setEventToEdit] = useState(null); // full details, loaded when Edit is clicked
  const [attendees, setAttendees] = useState([]);
  const [performerId, setPerformerId] = useState("");
  const [hostingFee, setHostingFee] = useState("50");
  const [confirmCancelId, setConfirmCancelId] = useState(null); // the event whose Cancel was clicked once
  const [isBusy, setIsBusy] = useState(false);

  function loadVenues() {
    return getOwnerVenues(user.userId)
      .then((rows) => {
        setVenues(rows);
        // Open the first venue the first time
        if (venueId === null && rows.length > 0) setVenueId(rows[0].venueId);
      })
      .catch((problem) => showToast("error", problem.message));
  }

  function loadEvents() {
    return getVenueEvents(user.userId, venueId)
      .then(setEvents)
      .catch((problem) => showToast("error", problem.message));
  }

  // Runs once: the venues and the two dropdown lists
  useEffect(() => {
    loadVenues();
    getCategories().then(setCategories).catch(() => {});
    getPerformers().then(setPerformers).catch(() => {});
  }, []);

  // Runs when another venue is chosen
  useEffect(() => {
    if (venueId === null) return;
    setEvents(null);
    setOpenPanel(null);
    setIsPosting(false);
    loadEvents();
  }, [venueId]);

  // Every action below has the same shape: call the API, show the result, load the list again.
  // The list is loaded again even after an error, because an error often means the page was out of date.
  // Returns true when the action worked.
  async function run(action, successText) {
    setIsBusy(true);
    let worked = true;
    try {
      await action();
      showToast("success", successText);
    } catch (problem) {
      showToast("error", problem.message);
      worked = false;
    }
    await loadEvents();
    setIsBusy(false);
    return worked;
  }

  async function handlePayFee(venue) {
    await run(() => payListingFee(user.userId, venue.venueId), `Listing fee paid for ${venue.name}.`);
    loadVenues();
  }

  async function handlePost(fields) {
    const worked = await run(() => postEvent(user.userId, { venueId, ...fields }), "Event posted.");
    if (worked) setIsPosting(false);
  }

  // Edit: load the full event first. Its rowVer is the version of the row at this moment.
  async function handleOpenEdit(eventId) {
    try {
      setEventToEdit(await getEvent(eventId));
      setOpenPanel({ eventId, kind: "edit" });
    } catch (problem) {
      showToast("error", problem.message);
    }
  }

  // Save: the rowVer the form loaded is sent back. sp_UpdateEvent only updates WHERE RowVer = @RowVer,
  // so if someone else saved in between (another tab), 0 rows change and the answer is
  // "The event was changed by someone else. Reload it and try again."
  async function handleUpdate(fields) {
    const worked = await run(
      () => updateEvent(user.userId, eventToEdit.eventId, { ...fields, rowVer: eventToEdit.rowVer }),
      "Event saved."
    );
    if (worked) setOpenPanel(null);
  }

  async function handleOpenAttendees(eventId) {
    try {
      setAttendees(await getEventAttendees(user.userId, eventId));
      setOpenPanel({ eventId, kind: "attendees" });
    } catch (problem) {
      showToast("error", problem.message);
    }
  }

  async function handleBook(submitEvent, eventId) {
    submitEvent.preventDefault();
    const worked = await run(
      () => bookPerformer(user.userId, eventId, Number(performerId), Number(hostingFee)),
      "Performer booked."
    );
    if (worked) setOpenPanel(null);
  }

  // Cancelling is not undoable, so the button must be clicked twice: once to ask, once to confirm.
  async function handleCancel(eventId) {
    if (confirmCancelId !== eventId) {
      setConfirmCancelId(eventId);
      return;
    }
    setConfirmCancelId(null);
    await run(() => cancelEvent(user.userId, eventId), "Event cancelled. Everyone with a reservation was notified.");
  }

  // Clicking the button of the open panel closes it
  function togglePanel(eventId, kind, open) {
    if (openPanel?.eventId === eventId && openPanel.kind === kind) {
      setOpenPanel(null);
    } else {
      open();
    }
  }

  if (venues === null) {
    return <div className="skeleton" style={{ height: 300 }} />;
  }

  if (venues.length === 0) {
    return <EmptyState picture="no_activities_yet" title="No venues" text={`${user.name} does not own a venue.`} />;
  }

  const venue = venues.find((v) => v.venueId === venueId);

  return (
    <>
      <div className="page-head">
        <span className="eyebrow">{user.name}</span>
        <h1 className="neon-text">My venues</h1>
      </div>

      <div className="grid" style={{ marginBottom: 28 }}>
        {venues.map((v, index) => (
          <div
            key={v.venueId}
            className={`list-row rise ${v.venueId === venueId ? "selected" : ""}`}
            style={{ "--i": index, alignItems: "flex-start" }}
          >
            <button className="link-button grow" style={{ color: "inherit", textDecoration: "none", textAlign: "left" }} onClick={() => setVenueId(v.venueId)}>
              <strong>{v.name}</strong>
              <div className="muted small">
                {v.address}, {v.areaName}
              </div>
              {v.avgRating != null && (
                <span className="rating">
                  <Spark /> {v.avgRating.toFixed(1)}
                </span>
              )}
            </button>
            {v.listingFeePaid ? (
              <span className="badge cyan">Fee paid</span>
            ) : (
              <button className="btn small" disabled={isBusy} onClick={() => handlePayFee(v)}>
                Pay listing fee
              </button>
            )}
          </div>
        ))}
      </div>

      {venue && (
        <div className="stack">
          <div className="row spread">
            <h2>Events at {venue.name}</h2>
            <button className="btn" onClick={() => setIsPosting(!isPosting)}>
              {isPosting ? "Close" : "+ Post an event"}
            </button>
          </div>

          {!venue.listingFeePaid && (
            <p className="muted small">This month's listing fee is not paid: posting and editing will be refused until it is.</p>
          )}

          {isPosting && (
            <EventForm event={null} categories={categories} submitText="Post event" isBusy={isBusy} onSubmit={handlePost} onCancel={() => setIsPosting(false)} />
          )}

          {events === null ? (
            <div className="list">
              {[0, 1, 2].map((number) => (
                <div key={number} className="skeleton row-shape" />
              ))}
            </div>
          ) : events.length === 0 ? (
            <EmptyState picture="no_activities_yet" title="No events yet" text="Post the first one." />
          ) : (
            <div className="list">
              {events.map((event, index) => {
                const isCancelled = event.status === "Cancelled";
                const hasStarted = new Date(event.startTime) <= new Date();
                const isFeatured = event.featuredUntil !== null && new Date(event.featuredUntil) > new Date();
                const canChange = !isCancelled && !hasStarted;
                const isOpen = (kind) => openPanel?.eventId === event.eventId && openPanel.kind === kind;

                return (
                  // One event = its row, plus the box open under it (if any)
                  <div key={event.eventId} className="stack rise" style={{ "--i": index, gap: 10 }}>
                    <div className="list-row" style={{ flexWrap: "wrap", opacity: canChange ? 1 : 0.6 }}>
                      <EventPhoto event={event} className="thumb" />
                      <div className="grow">
                        <a href={`#/event/${event.eventId}`} style={{ color: "inherit", fontWeight: 700 }}>
                          {event.title}
                        </a>{" "}
                        {isCancelled && <span className="badge outline">Cancelled</span>}
                        {isFeatured && <span className="badge cyan">Featured</span>}
                        {hasStarted && !isCancelled && <span className="badge">Past</span>}
                        <div className="muted small">
                          {event.categoryName} · {formatWhen(event.startTime, event.endTime)} · {event.reservedCount} of {event.capacity} reserved
                        </div>
                        <div className="meter" style={{ marginTop: 6, maxWidth: 260 }}>
                          <span style={{ width: `${(event.reservedCount / event.capacity) * 100}%` }} />
                        </div>
                      </div>

                      <div className="row">
                        <button className="btn ghost small" onClick={() => togglePanel(event.eventId, "attendees", () => handleOpenAttendees(event.eventId))}>
                          Attendees
                        </button>
                        {canChange && (
                          <>
                            <button className="btn ghost small" onClick={() => togglePanel(event.eventId, "edit", () => handleOpenEdit(event.eventId))}>
                              Edit
                            </button>
                            <button className="btn ghost small" onClick={() => togglePanel(event.eventId, "performer", () => setOpenPanel({ eventId: event.eventId, kind: "performer" }))}>
                              Book performer
                            </button>
                            {!isFeatured && (
                              <button className="btn ghost small" disabled={isBusy} onClick={() => run(() => featureEvent(user.userId, event.eventId), "Event featured: it is now listed first.")}>
                                Feature
                              </button>
                            )}
                            <button className="btn danger small" disabled={isBusy} onClick={() => handleCancel(event.eventId)}>
                              {confirmCancelId === event.eventId ? "Click again to confirm" : "Cancel event"}
                            </button>
                          </>
                        )}
                      </div>
                    </div>

                    {isOpen("edit") && (
                      // key: if the event is loaded again, the form starts again from the new values
                      <EventForm key={eventToEdit.rowVer} event={eventToEdit} categories={categories} submitText="Save changes" isBusy={isBusy} onSubmit={handleUpdate} onCancel={() => setOpenPanel(null)} />
                    )}

                    {isOpen("attendees") && (
                      <div className="panel">
                        {attendees.length === 0 ? (
                          <p className="muted">No active reservations.</p>
                        ) : (
                          <table className="table">
                            <thead>
                              <tr>
                                <th>Name</th>
                                <th>Email</th>
                                <th>Reserved</th>
                              </tr>
                            </thead>
                            <tbody>
                              {attendees.map((attendee) => (
                                <tr key={attendee.reservationId}>
                                  <td>{attendee.name}</td>
                                  <td className="muted">{attendee.email}</td>
                                  <td className="muted">{formatDateTime(attendee.createdAt)}</td>
                                </tr>
                              ))}
                            </tbody>
                          </table>
                        )}
                      </div>
                    )}

                    {isOpen("performer") && (
                      <form className="panel form-grid" onSubmit={(submitEvent) => handleBook(submitEvent, event.eventId)}>
                        <label>
                          Performer
                          <select required value={performerId} onChange={(e) => setPerformerId(e.target.value)}>
                            <option value="">Choose...</option>
                            {performers.map((performer) => (
                              <option key={performer.performerId} value={performer.performerId}>
                                {performer.name} ({performer.performanceType})
                              </option>
                            ))}
                          </select>
                        </label>
                        <label>
                          Hosting fee the performer pays ($)
                          <input type="number" required min={0} step="0.01" value={hostingFee} onChange={(e) => setHostingFee(e.target.value)} />
                        </label>
                        <div className="row wide">
                          <button className="btn" disabled={isBusy}>
                            Book
                          </button>
                          <span className="muted small">A performer cannot be on two events at the same time (trg_EventPerformers_NoOverlap).</span>
                        </div>
                      </form>
                    )}
                  </div>
                );
              })}
            </div>
          )}
        </div>
      )}
    </>
  );
}
