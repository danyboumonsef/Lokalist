import { useEffect, useState } from "react";
import { canOpen, homeFor, PAGE_ROLES, pageAfterSignIn, rememberThisPage, ROLE_NAMES } from "./account.js";
import { API_URL, getHealth } from "./api.js";
import Backdrop from "./components/Backdrop.jsx";
import EmptyState from "./components/EmptyState.jsx";
import Header from "./components/Header.jsx";
import Toast from "./components/Toast.jsx";
import AdminPage from "./pages/AdminPage.jsx";
import EventPage from "./pages/EventPage.jsx";
import OwnerPage from "./pages/OwnerPage.jsx";
import ReservationsPage from "./pages/ReservationsPage.jsx";
import ReviewsPage from "./pages/ReviewsPage.jsx";
import SignInPage from "./pages/SignInPage.jsx";
import SignUpPage from "./pages/SignUpPage.jsx";
import TodayPage from "./pages/TodayPage.jsx";

// The part of the address after # says which page is open:
//   #/                   -> [""]                    Today
//   #/event/12           -> ["event", "12"]         Event 12
//   #/reservations       -> ["reservations"]
//   #/sign-in/business   -> ["sign-in", "business"] the business sign-in page
//   #/sign-up            -> ["sign-up"]             create a visitor account
// Changing the # part never reloads the page, and the browser's Back button works by itself.
function readRoute() {
  return window.location.hash.replace(/^#\/?/, "").split("/"); // the pattern removes the leading # or #/
}

// The signed-in user is kept in sessionStorage, which belongs to one browser tab.
// Two tabs can therefore be two different users at the same time (needed for the concurrency demo).
function readSavedUser() {
  const saved = sessionStorage.getItem("user");
  return saved ? JSON.parse(saved) : null;
}

export default function App() {
  const [route, setRoute] = useState(readRoute());
  const [user, setUser] = useState(readSavedUser());
  const [toast, setToast] = useState(null);
  const [health, setHealth] = useState("Checking the API...");
  const [isHealthy, setIsHealthy] = useState(false);

  // Runs once: from now on, when the # part of the address changes, read it again.
  useEffect(() => {
    const onHashChange = () => setRoute(readRoute());
    window.addEventListener("hashchange", onHashChange);
    return () => window.removeEventListener("hashchange", onHashChange);
  }, []);

  // Runs once: ask the API whether it can reach the database.
  useEffect(() => {
    getHealth()
      .then((answer) => {
        setHealth(`API: ${answer.api} | Database: ${answer.database}`);
        setIsHealthy(answer.ok);
      })
      .catch(() => setHealth(`API not reachable at ${API_URL}`));
  }, []);

  // Each kind of account then opens its own page: a business its venues, the admin the reports,
  // a visitor the page they were on before signing in (account.js).
  function handleSignIn(signedInUser) {
    sessionStorage.setItem("user", JSON.stringify(signedInUser));
    setUser(signedInUser);
    showToast("success", `Welcome, ${signedInUser.name}`);
    // replace, not a normal change: Back must not open the sign-in form again
    window.location.replace(pageAfterSignIn(signedInUser));
    // Read the new address now, in the same update as the user, so the old page is never drawn with the new user
    setRoute(readRoute());
  }

  function handleSignOut() {
    sessionStorage.removeItem("user");
    setUser(null);
    window.location.hash = "#/";
    setRoute(readRoute());
  }

  // Every page receives this function to report a result: showToast("error", "The event is full.")
  function showToast(type, text) {
    setToast({ type, text, id: Date.now() });
  }

  // Choose the page from the address.
  const pageName = route[0];
  const pageRole = PAGE_ROLES[pageName]; // "Any", "Owner" or "Admin"; undefined when everyone may open it
  let page;
  if (pageName === "") {
    page = <TodayPage />;
  } else if (pageName === "event") {
    page = <EventPage eventId={Number(route[1])} user={user} showToast={showToast} />;
  } else if ((pageName === "sign-in" || pageName === "sign-up") && user) {
    page = (
      <EmptyState picture="no_activities_yet" title={`You're signed in as ${user.name}`}>
        <a className="btn" href={homeFor(user)}>Go to my page</a>
      </EmptyState>
    );
  } else if (pageName === "sign-in") {
    page = <SignInPage forBusiness={route[1] === "business"} onSignIn={handleSignIn} />;
  } else if (pageName === "sign-up") {
    page = <SignUpPage onSignIn={handleSignIn} />;
  } else if (pageRole && !user) {
    // A guest: point to the right sign-in page. The click remembers this page, so they come back to it.
    const forBusiness = pageRole === "Owner";
    const text = pageRole === "Any" ? "This page is about your account." : `This page is for ${ROLE_NAMES[pageRole].toLowerCase()} accounts.`;
    page = (
      <EmptyState picture="no_activities_yet" title="Sign in first" text={text}>
        <a className="btn" href={forBusiness ? "#/sign-in/business" : "#/sign-in"} onClick={rememberThisPage}>
          {forBusiness ? "Sign in as a business" : "Sign in"}
        </a>
      </EmptyState>
    );
  } else if (!canOpen(pageName, user)) {
    // Signed in with another kind of account (a visitor typing #/admin). The procedures would refuse anyway.
    page = (
      <EmptyState
        picture="no_results"
        title={`This page is for ${ROLE_NAMES[pageRole].toLowerCase()} accounts`}
        text={`You're signed in with a ${ROLE_NAMES[user.role].toLowerCase()} account.`}
      >
        <a className="btn" href={homeFor(user)}>Go to my page</a>
      </EmptyState>
    );
  } else if (pageName === "reservations") {
    page = <ReservationsPage user={user} showToast={showToast} />;
  } else if (pageName === "reviews") {
    page = <ReviewsPage user={user} showToast={showToast} />;
  } else if (pageName === "owner") {
    page = <OwnerPage user={user} showToast={showToast} />;
  } else if (pageName === "admin") {
    page = <AdminPage />;
  } else {
    page = (
      <EmptyState picture="no_results" title="Page not found">
        <a className="btn" href="#/">Back to today</a>
      </EmptyState>
    );
  }

  return (
    <div className="app">
      <Backdrop />
      <Header page={pageName} user={user} onSignOut={handleSignOut} />

      {/* key: when the address or the user changes, React builds the page again from nothing,
          so it loads fresh data and its fade-in animation plays */}
      <main className="page" key={route.join("/") + (user?.userId ?? "")}>
        {page}
      </main>

      <footer className="footer">
        <span className={`dot ${isHealthy ? "ok" : ""}`} />
        {health}
      </footer>

      {toast && <Toast toast={toast} onClose={() => setToast(null)} />}
    </div>
  );
}
