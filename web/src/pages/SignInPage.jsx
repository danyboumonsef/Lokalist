import { useState } from "react";
import { signIn, signInAs } from "../api.js";
import Spark from "../components/Spark.jsx";

// The two sign-in pages, one component (as in the mobile app):
//   #/sign-in            for visitors: email + password (sp_SignIn), for accounts made on the sign-up page
//   #/sign-in/business   "Lokalist for businesses", for venue owners: email only, unchanged (sp_GetUserByEmail)
// Where you land depends on the Role saved in the database, not on the page.
//
// The generated demo accounts (visitor1, admin...) have no password. On the visitor page their buttons sign in
// at once with "sign in as". An account that has a password cannot use "sign in as": the database refuses it.

// What each page says, side by side so the two versions are easy to compare.
const PAGES = {
  visitor: {
    eyebrow: "Welcome back",
    title: "Sign in",
    text: "Reserve a place at tonight's events, keep track of your reservations, and review what you went to.",
    photo: "/photos/trivia-3.jpg",
    tagline: "Tonight, near you.",
    points: ["Reserving is free", "Told at once if a venue cancels", "Review the events you went to"],
    demoEmails: ["visitor1@example.com", "visitor2@example.com", "admin@example.com"],
    switchQuestion: "Own a venue?",
    switchText: "Lokalist for businesses",
    switchTo: "#/sign-in/business",
  },
  business: {
    eyebrow: "Lokalist for businesses",
    title: "Sign in to your venue",
    text: "Post what your venue hosts each day, feature an event at the top of Today, and book performers.",
    photo: "/photos/jazz-1.jpg",
    tagline: "Fill your venue tonight.",
    points: ["Post tonight's events in a minute", "Featured events are listed first", "See who reserved a place"],
    demoEmails: ["owner1@example.com", "owner2@example.com"],
    switchQuestion: "Not a business?",
    switchText: "Sign in as a visitor",
    switchTo: "#/sign-in",
  },
};

export default function SignInPage({ forBusiness, onSignIn }) {
  const page = forBusiness ? PAGES.business : PAGES.visitor;
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState("");
  const [isBusy, setIsBusy] = useState(false);

  // signInNow is the API call to make: a password sign-in, or "sign in as" for an account with no password.
  async function trySignIn(signInNow) {
    setError("");
    setIsBusy(true);
    try {
      const user = await signInNow();
      onSignIn(user); // App keeps the user and opens the right page for their role
    } catch (problem) {
      setError(problem.message); // "Email or password is incorrect."
      setIsBusy(false);
    }
  }

  function handleSubmit(event) {
    event.preventDefault(); // stop the browser from reloading the page, which is what a form does by default
    if (forBusiness) {
      trySignIn(() => signInAs(email.trim()));
    } else {
      trySignIn(() => signIn(email.trim(), password));
    }
  }

  // Business page: the button fills the email, as before. Visitor page: the demo account has no password,
  // so the button signs in at once.
  function handleDemoAccount(demoEmail) {
    if (forBusiness) {
      setEmail(demoEmail);
    } else {
      trySignIn(() => signInAs(demoEmail));
    }
  }

  return (
    <div className="sign-in-page">
      <div className="sign-in-photo rise">
        <img src={page.photo} alt="" />
        <div className="sign-in-photo-text">
          <h2>{page.tagline}</h2>
          <ul className="points">
            {page.points.map((point) => (
              <li key={point}>
                <Spark /> {point}
              </li>
            ))}
          </ul>
        </div>
      </div>

      <form className="card stack sign-in-form rise" style={{ "--i": 1 }} onSubmit={handleSubmit}>
        <span className="eyebrow">{page.eyebrow}</span>
        <h1 className="neon-text">{page.title}</h1>
        <p className="muted">{page.text}</p>

        <label>
          Email
          <input
            type="email"
            required
            maxLength={255}
            autoFocus
            placeholder={forBusiness ? page.demoEmails[0] : "you@example.com"}
            value={email}
            onChange={(event) => setEmail(event.target.value)}
          />
        </label>

        {!forBusiness && (
          <label>
            Password
            <input
              type="password"
              required
              maxLength={100}
              autoComplete="current-password"
              value={password}
              onChange={(event) => setPassword(event.target.value)}
            />
          </label>
        )}

        {error && <p className="small" style={{ color: "var(--pink)" }}>{error}</p>}

        <button className="btn big" disabled={isBusy}>
          {isBusy ? "Signing in..." : "Sign in"}
        </button>

        {!forBusiness && (
          <p className="small">
            New here? <a href="#/sign-up">Create an account</a>
          </p>
        )}

        <p className="muted small">
          {forBusiness ? "Demo accounts:" : "Demo accounts (generated, no password):"}{" "}
          {page.demoEmails.map((demoEmail) => (
            <button
              key={demoEmail}
              type="button"
              className="link-button"
              style={{ marginRight: 8 }}
              disabled={isBusy}
              onClick={() => handleDemoAccount(demoEmail)}
            >
              {demoEmail.split("@")[0]}
            </button>
          ))}
        </p>

        <a href={sessionStorage.getItem("returnTo") ?? "#/"} className="small">
          Not now, keep looking around
        </a>

        <a className="switch-panel" href={page.switchTo}>
          <span>
            <span className="muted small">{page.switchQuestion}</span>
            <strong>{page.switchText}</strong>
          </span>
          <span className="switch-arrow" aria-hidden="true">›</span>
        </a>
      </form>
    </div>
  );
}
