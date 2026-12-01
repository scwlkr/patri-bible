import { createRoot } from "react-dom/client";
import { browserSupportState, currentBrowserCapabilities } from "./browser-support.ts";
import { ReaderApplication } from "./reader/application.tsx";
import { UnsupportedBrowser } from "./reader/availability.tsx";

import "../theme/tokens.css";
import "../theme/tailwind.css";
import "../theme/site-shell.css";
import "../app-store.css";
import "./reader.css";
import "../theme/components.css";

const root = document.getElementById("root");
if (!root) throw new Error("Missing application root");
createRoot(root).render(
  browserSupportState(currentBrowserCapabilities()) === "supported-browser"
    ? <ReaderApplication />
    : <UnsupportedBrowser />,
);
