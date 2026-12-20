import Spark from "./Spark.jsx";

// Eight sparks that fly out in a circle, shown once after something succeeds.
// Each spark gets its direction in --angle-out (0, 45, 90... degrees); the "burst" animation does the rest.
export default function SparkBurst() {
  const angles = [0, 45, 90, 135, 180, 225, 270, 315];

  return (
    <div className="burst" aria-hidden="true">
      {angles.map((angle, index) => (
        <Spark key={angle} style={{ "--angle-out": `${angle}deg`, color: index % 2 === 0 ? "var(--pink)" : "var(--cyan)" }} />
      ))}
    </div>
  );
}
