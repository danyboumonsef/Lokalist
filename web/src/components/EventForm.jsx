import { useState } from "react";
import { toInputDateTime } from "../format.js";

// The form an owner fills to post a new event or to edit one.
// event is the event being edited, or null for a new one.
// onSubmit receives the fields; the page decides which procedure they go to (sp_PostEvent or sp_UpdateEvent).
export default function EventForm({ event, categories, submitText, isBusy, onSubmit, onCancel }) {
  const [title, setTitle] = useState(event?.title ?? "");
  const [description, setDescription] = useState(event?.description ?? "");
  const [categoryId, setCategoryId] = useState(event?.categoryId ?? categories[0]?.categoryId ?? 0);
  const [startTime, setStartTime] = useState(event ? toInputDateTime(event.startTime) : "");
  const [endTime, setEndTime] = useState(event ? toInputDateTime(event.endTime) : "");
  const [capacity, setCapacity] = useState(event?.capacity ?? 50);

  function handleSubmit(submitEvent) {
    submitEvent.preventDefault();
    onSubmit({
      title: title.trim(),
      description: description.trim(),
      categoryId: Number(categoryId),
      startTime, // "2026-11-16T20:00", read by the API as a DateTime
      endTime,
      capacity: Number(capacity),
    });
  }

  // required, min and maxLength let the browser stop the obvious mistakes before anything is sent.
  // They are a convenience only: the same rules are checked again in the API and enforced in the database
  // (CK_Events_EndAfterStart, the capacity check in the procedure...).
  return (
    <form className="panel form-grid" onSubmit={handleSubmit}>
      <label className="wide">
        Title
        <input required maxLength={150} value={title} onChange={(e) => setTitle(e.target.value)} />
      </label>

      <label className="wide">
        Description
        <textarea maxLength={1000} value={description} onChange={(e) => setDescription(e.target.value)} />
      </label>

      <label>
        Category
        <select value={categoryId} onChange={(e) => setCategoryId(e.target.value)}>
          {categories.map((category) => (
            <option key={category.categoryId} value={category.categoryId}>
              {category.name}
            </option>
          ))}
        </select>
      </label>

      <label>
        Capacity
        <input type="number" required min={1} value={capacity} onChange={(e) => setCapacity(e.target.value)} />
      </label>

      <label>
        Starts
        <input type="datetime-local" required value={startTime} onChange={(e) => setStartTime(e.target.value)} />
      </label>

      <label>
        Ends
        <input type="datetime-local" required value={endTime} onChange={(e) => setEndTime(e.target.value)} />
      </label>

      <div className="row wide">
        <button className="btn" disabled={isBusy}>
          {isBusy ? "Saving..." : submitText}
        </button>
        <button type="button" className="btn ghost" onClick={onCancel}>
          Close
        </button>
      </div>
    </form>
  );
}
