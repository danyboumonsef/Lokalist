// The four-point spark from the Lokalist logo, used as a small decoration everywhere:
// background stars, the rating symbol, the burst after a reservation.
// It takes the colour of the text around it (fill: currentColor in styles.css).
export default function Spark({ style }) {
  return (
    <svg className="spark" viewBox="-50 -50 100 100" style={style} aria-hidden="true">
      <path d="M0 -50Q10 -10 50 0Q10 10 0 50Q-10 10 -50 0Q-10 -10 0 -50Z" />
    </svg>
  );
}
