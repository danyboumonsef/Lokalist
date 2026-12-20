// The one place that knows where the API lives. Every page calls the API through this file.
// One function per endpoint, and each endpoint runs one stored procedure (named in the comment).

// Locally it is http://localhost:5000. A deployed build sets VITE_API_URL (see web/.env.example).
export const API_URL = import.meta.env.VITE_API_URL || "http://localhost:5000";

// Sends one request and returns the JSON answer.
// When the API answers with an error (400, 409...), its body is { message: "The event is full." }.
// That message is thrown as an Error, so a page can show it with: catch (error) { ... error.message ... }
async function request(method, path, body) {
  const options = { method, headers: { "Content-Type": "application/json" } };
  if (body !== undefined) {
    options.body = JSON.stringify(body);
  }

  let response;
  try {
    response = await fetch(API_URL + path, options);
  } catch {
    // fetch itself only fails when the server cannot be reached at all
    throw new Error("Cannot reach the server. Is the API running?");
  }

  // Only read the body as JSON when it is JSON. A 204 ("done, nothing to send back") has no body,
  // and an address the API does not know answers 404 with no body.
  const isJson = response.headers.get("Content-Type")?.includes("application/json");
  const data = isJson ? await response.json() : null;
  if (!response.ok) {
    throw new Error(data?.message ?? "Something went wrong.");
  }
  return data;
}

// encodeURIComponent makes any text safe to put in an address (spaces, quotes, &, ...).
// This is not the SQL injection defence: that is the parameter in the stored procedure.
const text = encodeURIComponent;

// ---------------------------------------------------------------------------------------------
// Setup check: can the API reach the database?
// ---------------------------------------------------------------------------------------------

// Answers { api, database, ok }. ok is false when the API runs but cannot reach the database (503).
export async function getHealth() {
  const response = await fetch(`${API_URL}/api/health`);
  const answer = await response.json();
  return { ...answer, ok: response.ok };
}

// ---------------------------------------------------------------------------------------------
// Lists for dropdowns
// ---------------------------------------------------------------------------------------------

export const getAreas = () => request("GET", "/api/areas"); // sp_GetAreas
export const getCategories = () => request("GET", "/api/categories"); // sp_GetCategories
export const getPerformers = () => request("GET", "/api/performers"); // sp_GetPerformers

// ---------------------------------------------------------------------------------------------
// Visitor
// ---------------------------------------------------------------------------------------------

// Accounts. All POST, so the email and the password travel in the body and not in the address.
// The password is sent as typed; the database hashes it (fn_HashPassword).
export const register = (username, email, password) =>
  request("POST", "/api/users/register", { username, email, password }); // sp_RegisterUser
export const signIn = (email, password) => request("POST", "/api/users/sign-in", { email, password }); // sp_SignIn
// "Sign in as", email only: accounts with no password (generated demo accounts, business and admin accounts)
export const signInAs = (email) => request("POST", "/api/users/sign-in-as", { email }); // sp_GetUserByEmail

// sp_GetEventsToday. categoryId is left out for "all categories".
export function getEventsToday(areaId, categoryId) {
  let path = `/api/events/today?areaId=${areaId}`;
  if (categoryId) {
    path += `&categoryId=${categoryId}`;
  }
  return request("GET", path);
}

export const searchEvents = (searchText) => request("GET", `/api/events/search?q=${text(searchText)}`); // sp_SearchEvents
export const getEvent = (eventId) => request("GET", `/api/events/${eventId}`); // sp_GetEventDetails
export const getEventPerformers = (eventId) => request("GET", `/api/events/${eventId}/performers`); // sp_GetEventPerformers

export const reserveSpot = (userId, eventId) => request("POST", "/api/reservations", { userId, eventId }); // sp_ReserveSpot
export const cancelReservation = (userId, reservationId) =>
  request("POST", `/api/reservations/${reservationId}/cancel`, { userId }); // sp_CancelReservation
export const getMyReservations = (userId, status) =>
  request("GET", `/api/reservations?userId=${userId}&status=${status}`); // sp_GetMyReservations

export const getMyNotifications = (userId) => request("GET", `/api/notifications?userId=${userId}`); // sp_GetMyNotifications
export const markNotificationsRead = (userId) => request("POST", "/api/notifications/read", { userId }); // sp_MarkNotificationsRead

export const getVenueReviews = (venueId) => request("GET", `/api/reviews/venue/${venueId}`); // sp_GetVenueReviews
export const getReviewableEvents =(userId) => request("GET", `/api/reviews/reviewable?userId=${userId}`); // sp_GetReviewableEvents
// review = { userId, eventId, comment, atmosphereScore, performanceScore, serviceScore, locationScore }
export const addReview = (review) => request("POST", "/api/reviews", review); // sp_AddReview

// ---------------------------------------------------------------------------------------------
// Owner. Every call sends ownerId; the procedure checks it against the venue's real owner.
// ---------------------------------------------------------------------------------------------

export const getOwnerVenues = (ownerId) => request("GET", `/api/venues?ownerId=${ownerId}`); // sp_GetOwnerVenues
export const getVenueEvents = (ownerId, venueId) => request("GET", `/api/venues/${venueId}/events?ownerId=${ownerId}`); // sp_GetVenueEvents
export const payListingFee = (ownerId, venueId) => request("POST", `/api/venues/${venueId}/listing-fee`, { ownerId }); // sp_PayListingFee
export const getEventAttendees = (ownerId, eventId) =>
  request("GET", `/api/events/${eventId}/attendees?ownerId=${ownerId}`); // sp_GetEventAttendees

// event = { venueId, categoryId, title, description, startTime, endTime, capacity }
export const postEvent = (ownerId, event) => request("POST", "/api/events", { ownerId, ...event }); // sp_PostEvent
// event also carries rowVer: the version of the row the form loaded (optimistic concurrency)
export const updateEvent = (ownerId, eventId, event) => request("PUT", `/api/events/${eventId}`, { ownerId, ...event }); // sp_UpdateEvent
export const cancelEvent = (ownerId, eventId) => request("POST", `/api/events/${eventId}/cancel`, { ownerId }); // sp_CancelEvent
export const featureEvent = (ownerId, eventId) => request("POST", `/api/events/${eventId}/feature`, { ownerId }); // sp_FeatureEvent
export const bookPerformer = (ownerId, eventId, performerId, hostingFee) =>
  request("POST", `/api/events/${eventId}/performers`, { ownerId, performerId, hostingFee }); // sp_BookPerformer

// ---------------------------------------------------------------------------------------------
// Admin
// ---------------------------------------------------------------------------------------------

export const getRevenueReport = () => request("GET", "/api/reports/revenue"); // sp_RevenueReport
export const getTopVenues = (topN) => request("GET", `/api/reports/top-venues?topN=${topN}`); // sp_TopVenuesByCategory
