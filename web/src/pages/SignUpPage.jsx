import { useState } from "react";
import { register } from "../api.js";
import Spark from "../components/Spark.jsx";

// #/sign-up: a visitor creates an account (sp_RegisterUser), and is signed in straight away.
// Business accounts are not created here (unchanged for now).
//
// The limits on the inputs (minLength, pattern...) only help the visitor before sending. The real rules are in
// the database: sp_RegisterUser checks the username, the email and the password, the UNIQUE constraints stop a
// second account with the same email or username, and only a salted hash of the password is stored.
export default function SignUpPage({ onSignIn }) {
  const [username, setUsername] = useState("");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState("");
  const [isBusy, setIsBusy] = useState(false);

  async function handleSubmit(event) {
    event.preventDefault(); // stop the browser from reloading the page, which is what a form does by default
    setError("");
    setIsBusy(true);
    try {
      const user = await register(username.trim(), email.trim(), password);
      onSignIn(user); // the new account is signed in at once
    } catch (problem) {
      setError(problem.message); // "An account with this email already exists."
      setIsBusy(false);
    }
  }

  return (
    <div className="sign-in-page">
      <div className="sign-in-photo rise">
        <img src="/photos/trivia-3.jpg" alt="" />
        <div className="sign-in-photo-text">
          <h2>Tonight, near you.</h2>
          <ul className="points">
            <li>
              <Spark /> Free, and takes a minute
            </li>
            <li>
              <Spark /> Reserve a place at tonight's events
            </li>
            <li>
              <Spark /> Review the events you went to
            </li>
          </ul>
        </div>
      </div>

      <form className="card stack sign-in-form rise" style={{ "--i": 1 }} onSubmit={handleSubmit}>
        <span className="eyebrow">New on Lokalist</span>
        <h1 className="neon-text">Create an account</h1>

        <label>
          Username
          <input
            required
            minLength={3}
            maxLength={30}
            pattern="[A-Za-z0-9._]+"
            title="Letters, digits, dots or underscores"
            autoComplete="username"
            autoFocus
            value={username}
            onChange={(event) => setUsername(event.target.value)}
          />
          <span className="muted small">3 to 30 characters: letters, digits, dots or underscores</span>
        </label>

        <label>
          Email
          <input
            type="email"
            required
            maxLength={255}
            autoComplete="email"
            value={email}
            onChange={(event) => setEmail(event.target.value)}
          />
        </label>

        <label>
          Password
          <input
            type="password"
            required
            minLength={8}
            maxLength={100}
            autoComplete="new-password"
            value={password}
            onChange={(event) => setPassword(event.target.value)}
          />
          <span className="muted small">At least 8 characters, with a letter and a digit</span>
        </label>

        {error && <p className="small" style={{ color: "var(--pink)" }}>{error}</p>}

        <button className="btn big" disabled={isBusy}>
          {isBusy ? "Creating your account..." : "Create account"}
        </button>

        <p className="small">
          Already have an account? <a href="#/sign-in">Sign in</a>
        </p>
      </form>
    </div>
  );
}
