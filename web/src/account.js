// The three kinds of account and which pages each one sees. The same idea as the Lokalist mobile app:
//   Visitor  finds events, reserves a place, reviews what they went to
//   Owner    a business: runs its venues and their events (shown on screen as "Business")
//   Admin    sees the revenue and the rankings
// Every account can reserve and review (the database does not limit that by role); a business and the admin
// also get their own page. The role comes from the Role column of Users ('Visitor', 'Owner', 'Admin'), read at sign-in.
//
// These rules only keep the app tidy: they hide links and pages. The real guard is in the database:
// every owner procedure checks that the user really owns the venue (sp_CheckVenueOwner), whatever page sent it.

// What the screen calls each role, and the colour of its badge (classes in styles.css)
export const ROLE_NAMES = { Visitor: "Visitor", Owner: "Business", Admin: "Admin" };
export const ROLE_BADGES = { Visitor: "outline", Owner: "cyan", Admin: "pink" };

// The pages that need an account: "Any" means any signed-in account, otherwise only that role.
// Every other page (Today, an event, sign-in) is open to everyone, guests too.
export const PAGE_ROLES = {
  reservations: "Any",
  reviews: "Any",
  owner: "Owner",
  admin: "Admin",
};

export function canOpen(pageName, user) {
  const role = PAGE_ROLES[pageName];
  if (role === undefined) return true; // open to everyone
  if (!user) return false; // needs an account
  return role === "Any" || user.role === role;
}

// Where each kind of account starts.
export function homeFor(user) {
  if (user.role === "Owner") return "#/owner";
  if (user.role === "Admin") return "#/admin";
  return "#/";
}

// A guest who goes to sign in comes back to the page they were on (for example the event they wanted to reserve).
// Every "Sign in" link calls this when clicked. The page is kept in sessionStorage, like the user: one per tab.
export function rememberThisPage() {
  const here = window.location.hash || "#/";
  // Moving between the sign-in pages and the sign-up page must not forget the page the guest came from
  if (!here.startsWith("#/sign-in") && !here.startsWith("#/sign-up")) {
    sessionStorage.setItem("returnTo", here);
  }
}

// Where to go once signed in. A business and the admin always start on their own page (as in the mobile app);
// a visitor goes back to the remembered page, if a visitor may open it.
export function pageAfterSignIn(user) {
  const returnTo = sessionStorage.getItem("returnTo") ?? "#/";
  sessionStorage.removeItem("returnTo");

  if (user.role !== "Visitor") {
    return homeFor(user);
  }
  const pageName = returnTo.split("/")[1] ?? ""; // "#/event/12" -> "event"
  return canOpen(pageName, user) ? returnTo : "#/";
}
