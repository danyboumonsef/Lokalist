import Spark from "./Spark.jsx";

// A score from 1 to 5, picked by clicking a spark (the review form has four of these).
// value is the current score (0 = nothing picked yet); onChange receives the new one.
export default function SparksInput({ label, value, onChange }) {
  return (
    <div className="row spread">
      <span>{label}</span>
      <div className="sparks-input">
        {[1, 2, 3, 4, 5].map((score) => (
          <button
            key={score}
            type="button"
            className={score <= value ? "lit" : ""}
            onClick={() => onChange(score)}
            aria-label={`${label}: ${score} out of 5`}
          >
            <Spark />
          </button>
        ))}
      </div>
    </div>
  );
}
