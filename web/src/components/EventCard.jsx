import { formatWhen, isHappeningNow } from "../format.js";
import EventPhoto from "./EventPhoto.jsx";
import Spark from "./Spark.jsx";

// One event in a grid: photo, title, venue, time, rating and places left.
// The whole card is a link to the event's page.
// index is the card's position in the list; the CSS uses it to make the cards appear one after the other.
export default function EventCard({ event, index }) {
  const isFull = event.placesLeft <= 0;

  return (
    <a
      className={`card event-card rise ${event.isFeatured ? "featured" : ""}`}
      href={`#/event/${event.eventId}`}
      style={{ "--i": index }}
    >
      <div className="banner">
        <EventPhoto event={event} />
        <div className="badges">
          {event.isFeatured && <span className="badge cyan">Featured</span>}
          {isHappeningNow(event) && <span className="badge pink now">Now</span>}
        </div>
      </div>

      <div className="card-body">
        <span className="eyebrow">{event.categoryName}</span>
        <h3>{event.title}</h3>
        <p className="muted small">
          {event.venueName}
          {/* Search results come from every area, so they say which one */}
          {event.areaName && ` · ${event.areaName}`}
        </p>

        <div className="card-foot">
          <span>{formatWhen(event.startTime, event.endTime)}</span>
          {/* A venue with no reviews yet has no rating (NULL in the database) */}
          {event.avgRating != null && (
            <span className="rating">
              <Spark /> {event.avgRating.toFixed(1)}
            </span>
          )}
          <span className={`pill ${isFull ? "full" : ""}`}>{isFull ? "Full" : `${event.placesLeft} left`}</span>
        </div>
      </div>
    </a>
  );
}
