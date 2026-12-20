import { useEffect } from "react";
import Spark from "./Spark.jsx";

// The message that slides up from the bottom of the screen: "Reserved", "The event is full."...
// toast is { type: "success" or "error", text, id }. It closes itself after 4 seconds.
export default function Toast({ toast, onClose }) {
  useEffect(() => {
    const timer = setTimeout(onClose, 4000);
    // If a new toast replaces this one first, cancel the old timer so it cannot close the new toast early
    return () => clearTimeout(timer);
  }, [toast.id]);

  return (
    // key: a new id makes React build a new element, so the slide-in animation plays again
    // role: screen readers read errors immediately and other messages when they are free
    <div key={toast.id} className={`toast ${toast.type}`} role={toast.type === "error" ? "alert" : "status"}>
      <Spark />
      {toast.text}
    </div>
  );
}
