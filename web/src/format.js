// Small helpers that turn database values into text for the screen.

// "2026-11-16T20:00:00" -> "8:00 PM"
export function formatTime(value) {
  return new Date(value).toLocaleTimeString([], { hour: "numeric", minute: "2-digit" });
}

// "2026-11-16T20:00:00" -> "Mon 16 Nov"
export function formatDay(value) {
  return new Date(value).toLocaleDateString([], { weekday: "short", day: "numeric", month: "short" });
}

// "Mon 16 Nov, 8:00 PM"
export function formatDateTime(value) {
  return `${formatDay(value)}, ${formatTime(value)}`;
}

// When an event happens: only the times if it is today, the day too if it is not.
export function formatWhen(startTime, endTime) {
  const times = `${formatTime(startTime)} – ${formatTime(endTime)}`;
  const isToday = new Date(startTime).toDateString() === new Date().toDateString();
  return isToday ? times : `${formatDay(startTime)} · ${times}`;
}

// 23900 -> "$23,900.00"
export function formatMoney(amount) {
  return Number(amount).toLocaleString("en-US", { style: "currency", currency: "USD" });
}

// "2026-11-01" -> "Nov 2026"
export function formatMonth(value) {
  return new Date(value).toLocaleDateString([], { month: "short", year: "numeric" });
}

// True while the event is running: it has started and has not ended.
export function isHappeningNow(event) {
  const now = new Date();
  return new Date(event.startTime) <= now && now < new Date(event.endTime);
}

// A Date -> "2026-11-16T20:00", the format <input type="datetime-local"> reads and writes.
// (toISOString would convert to UTC and shift the hour, so the parts are put together by hand.)
export function toInputDateTime(value) {
  const date = new Date(value);
  const two = (number) => String(number).padStart(2, "0");
  return (
    `${date.getFullYear()}-${two(date.getMonth() + 1)}-${two(date.getDate())}` +
    `T${two(date.getHours())}:${two(date.getMinutes())}`
  );
}

// The banner picture of each category (files in web/public/categories).
// The keys are the names in the Categories table. A new category shows other.svg until it gets a line here.
const BANNERS = {
  "Trivia Night": "trivia",
  "Live Music": "liveMusic",
  "Karaoke": "mic",
  "Stand-up Comedy": "comedy",
  "DJ Night": "dj",
  "Themed Night": "other",
  "Happy Hour": "cocktail",
  "Open Mic": "mic",
  "Board Games": "games",
  "Sports Screening": "sports",
};

export function bannerFor(categoryName) {
  const file = BANNERS[categoryName] ?? "other";
  return `/categories/${file}.svg`;
}

// The photos of each category (files in web/public/photos, the same Unsplash photos as the mobile project;
// credits in photos/CREDITS.md). The keys are the names in the Categories table.
// A category with no line here uses the general photos.
const GENERAL_PHOTOS = ["general-1", "general-2", "general-3", "general-4"];
const PHOTOS = {
  "Trivia Night": ["trivia-1", "trivia-2", "trivia-3", "trivia-4", "trivia-5"],
  "Live Music": ["jazz-1", "jazz-2", "jazz-3", "jazz-4"],
  "Board Games": ["board-1", "board-2", "board-3", "board-4", "board-5", "board-6"],
  "Sports Screening": ["sports-3", "sports-4", "sports-1", "sports-2"],
  // The six categories with no photos of their own borrow the closest ones, each starting from a different photo
  "Open Mic": ["jazz-3", "jazz-2", "jazz-4", "general-4"],
  "Karaoke": ["trivia-3", "jazz-3", "general-4", "general-1"],
  "Stand-up Comedy": ["general-4", "trivia-2", "trivia-4", "trivia-3"],
  "DJ Night": ["general-3", "trivia-3", "general-4", "jazz-2"],
  "Themed Night": ["general-1", "general-3", "trivia-4", "general-4"],
  "Happy Hour": ["general-2", "trivia-1", "general-1", "jazz-2"],
};

// One photo per event, chosen from its EventID: the same event always shows the same photo,
// and events of the same category usually show different ones.
// (The database stores no picture: the photo only depends on the category and the ID.)
export function photoFor(event) {
  const photos = PHOTOS[event.categoryName] ?? GENERAL_PHOTOS;
  // Add up the digits of the ID (1357 -> 1+3+5+7 = 16), then keep the remainder by the number of photos.
  // Not simply EventID % photos.length: the seed numbers each venue's events 10 by 10, so today's events of one
  // category are exactly 100 apart, and "% 5" would give every trivia night the same photo.
  const digitSum = String(event.eventId)
    .split("")
    .reduce((sum, digit) => sum + Number(digit), 0);
  return `/photos/${photos[digitSum % photos.length]}.jpg`;
}
