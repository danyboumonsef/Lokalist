import { rememberThisPage, ROLE_BADGES, ROLE_NAMES } from "../account.js";
import Logo from "./Logo.jsx";

// The bar at the top: logo, links to the pages, and who is signed in.
// page is the first part of the address (#/reservations -> "reservations"), used to mark the open link.
export default function Header({ page, user, onSignOut }) {
  // Every account can reserve and review; a business and the admin also get their own page (account.js).
  // This only hides links: the real check is in the stored procedures (an owner procedure refuses a user who is not the owner).
  const links = [{ page: "", text: "Today" }];
  if (user) {
    links.push({ page: "reservations", text: "My reservations" });
    links.push({ page: "reviews", text: "Reviews" });
  }
  if (user?.role === "Owner") {
    links.push({ page: "owner", text: "My venues" });
  }
  if (user?.role === "Admin") {
    links.push({ page: "admin", text: "Admin" });
  }

  return (
    <header className="header">
      <Logo />

      <nav className="nav">
        {links.map((link) => (
          <a key={link.page} href={`#/${link.page}`} className={link.page === page ? "current" : ""}>
            {link.text}
          </a>
        ))}
      </nav>

      {user ? (
        <div className="user-chip">
          <span className="avatar">{user.name[0]}</span>
          <span className="user-name">{user.name}</span>
          <span className={`badge ${ROLE_BADGES[user.role]}`}>{ROLE_NAMES[user.role]}</span>
          <button className="btn ghost small" onClick={onSignOut}>
            Sign out
          </button>
        </div>
      ) : (
        // A guest gets two ways in, as in the mobile app: one for visitors, one for venue owners.
        // The click remembers this page, so the guest comes back to it after signing in.
        <div className="row" style={{ gap: 8, flexWrap: "nowrap" }}>
          <a className="btn ghost small" href="#/sign-in/business" onClick={rememberThisPage}>
            For businesses
          </a>
          <a className="btn" href="#/sign-in" onClick={rememberThisPage}>
            Sign in
          </a>
        </div>
      )}
    </header>
  );
}
