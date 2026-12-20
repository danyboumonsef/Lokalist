import { createRoot } from "react-dom/client";
import App from "./App.jsx";
import "./styles.css"; // colours, layout, every component's look
import "./animations.css"; // everything that moves

createRoot(document.getElementById("root")).render(<App />);
