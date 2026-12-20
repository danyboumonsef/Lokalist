import { useState } from "react";
import { bannerFor, photoFor } from "../format.js";

// An event's photo (photoFor in format.js chooses it from the event's category).
// If the photo cannot load, the category's drawn banner takes its place, so there is never a broken picture.
// className is optional: "thumb" makes it the small picture of a list row.
export default function EventPhoto({ event, className }) {
  const [failed, setFailed] = useState(false);

  return (
    <img
      className={className}
      src={failed ? bannerFor(event.categoryName) : photoFor(event)}
      alt=""
      loading="lazy"
      onError={() => setFailed(true)}
    />
  );
}
