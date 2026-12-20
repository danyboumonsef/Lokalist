import { useEffect, useState } from "react";
import { cancelReservation, getMyNotifications, getMyReservations, markNotificationsRead } from "../api.js";
import EmptyState from "../components/EmptyState.jsx";
import { formatDateTime, formatWhen } from "../format.js";

// My reservations (sp_GetMyReservations, the key query on the 300,000-row table)
// and my notifications (sp_GetMyNotifications).
export default function ReservationsPage({ user, showToast }) {
  const [status, setStatus] = useState("Active"); // which tab is open: "Active" or "Cancelled"
  const [reservations, setReservations] = useState(null); // null = still loading
  const [notifications, setNotifications] = useState([]);
  const [busyId, setBusyId] = useState(null); // the reservation being cancelled right now

  function loadReservations() {
    return getMyReservations(user.userId, status)
      .then(setReservations)
      .catch((problem) => showToast("error", problem.message));
  }

  function loadNotifications() {
    return getMyNotifications(user.userId)
      .then(setNotifications)
      .catch(() => {});
  }

  // Runs when the tab changes (and once at the start)
  useEffect(() => {
    setReservations(null);
    loadReservations();
  }, [status]);

  useEffect(() => {
    loadNotifications();
  }, []);

  async function handleCancel(reservationId) {
    setBusyId(reservationId);
    try {
      await cancelReservation(user.userId, reservationId);
      showToast("success", "Reservation cancelled.");
    } catch (problem) {
      showToast("error", problem.message);
    }
    await loadReservations();
    setBusyId(null);
  }

  async function handleMarkRead() {
    await markNotificationsRead(user.userId).catch((problem) => showToast("error", problem.message));
    loadNotifications();
  }

  const unreadCount = notifications.filter((notification) => !notification.isRead).length;

  return (
    <>
      <div className="page-head">
        <span className="eyebrow">{user.name}</span>
        <h1 className="neon-text">My reservations</h1>
      </div>

      <div className="two-columns">
        <div className="stack">
          <div className="chips">
            {["Active", "Cancelled"].map((tab) => (
              <button key={tab} className={`chip ${status === tab ? "selected" : ""}`} onClick={() => setStatus(tab)}>
                {tab}
              </button>
            ))}
          </div>

          {reservations === null ? (
            <div className="list">
              {[0, 1, 2].map((number) => (
                <div key={number} className="skeleton row-shape" />
              ))}
            </div>
          ) : reservations.length === 0 ? (
            <EmptyState picture="no_activities_yet" title={`No ${status.toLowerCase()} reservations`}>
              <a className="btn" href="#/">See today's events</a>
            </EmptyState>
          ) : (
            <div className="list">
              {reservations.map((reservation, index) => {
                const hasStarted = new Date(reservation.startTime) <= new Date();
                return (
                  <div key={reservation.reservationId} className="list-row rise" style={{ "--i": index }}>
                    <div className="grow">
                      <a href={`#/event/${reservation.eventId}`} style={{ color: "inherit", fontWeight: 700 }}>
                        {reservation.title}
                      </a>
                      <div className="muted small">
                        {reservation.venueName} · {formatWhen(reservation.startTime, reservation.endTime)}
                      </div>
                    </div>

                    {reservation.eventStatus === "Cancelled" && <span className="badge outline">Event cancelled</span>}
                    {hasStarted && reservation.status === "Active" && <span className="badge">Attended</span>}

                    {/* A reservation can be cancelled until the event starts (the procedure checks it too) */}
                    {reservation.status === "Active" && !hasStarted && (
                      <button
                        className="btn danger small"
                        disabled={busyId === reservation.reservationId}
                        onClick={() => handleCancel(reservation.reservationId)}
                      >
                        {busyId === reservation.reservationId ? "Cancelling..." : "Cancel"}
                      </button>
                    )}
                  </div>
                );
              })}
            </div>
          )}
        </div>

        <div className="card padded stack">
          <div className="row spread">
            <h2>
              Notifications {unreadCount > 0 && <span className="badge pink">{unreadCount} new</span>}
            </h2>
            {unreadCount > 0 && (
              <button className="btn ghost small" onClick={handleMarkRead}>
                Mark all read
              </button>
            )}
          </div>

          {notifications.length === 0 && <p className="muted">Nothing yet. If a venue cancels an event you reserved, it shows here.</p>}

          {notifications.map((notification, index) => (
            <div key={notification.notificationId} className="row rise" style={{ "--i": index, alignItems: "flex-start", flexWrap: "nowrap" }}>
              <span className={`dot ${notification.isRead ? "" : "on"}`} style={{ marginTop: 7 }} />
              <div>
                {notification.message}
                <div className="muted small">{formatDateTime(notification.createdAt)}</div>
              </div>
            </div>
          ))}
        </div>
      </div>
    </>
  );
}
