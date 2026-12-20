import Spark from "./Spark.jsx";

// Where each background spark sits (percent of the screen), its size and its colour.
const SPARKS = [
  { left: "6%", top: "18%", size: 14, color: "var(--cyan)" },
  { left: "14%", top: "62%", size: 9, color: "var(--pink)" },
  { left: "27%", top: "9%", size: 8, color: "#fff" },
  { left: "38%", top: "78%", size: 12, color: "var(--cyan)" },
  { left: "52%", top: "14%", size: 10, color: "var(--pink)" },
  { left: "63%", top: "55%", size: 7, color: "#fff" },
  { left: "74%", top: "24%", size: 15, color: "var(--cyan)" },
  { left: "83%", top: "70%", size: 10, color: "var(--pink)" },
  { left: "92%", top: "38%", size: 8, color: "#fff" },
  { left: "46%", top: "42%", size: 6, color: "var(--dim)" },
];

// The picture behind every page: two soft glows that drift and a few sparks that twinkle.
// It is fixed to the screen and ignores the mouse (pointer-events: none in styles.css).
export default function Backdrop() {
  return (
    <div className="backdrop" aria-hidden="true">
      <div className="glow pink" />
      <div className="glow cyan" />
      {SPARKS.map((spark, index) => (
        <Spark
          key={index}
          style={{ left: spark.left, top: spark.top, width: spark.size, height: spark.size, color: spark.color, "--i": index }}
        />
      ))}
    </div>
  );
}
