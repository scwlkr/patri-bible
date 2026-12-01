import { createElement as h, type ReactNode } from "react";
import { APP_STORE_URL } from "../../../app-store.ts";
import { Button } from "../ui/button.ts";
import { Popover } from "../ui/popover.ts";

export function AppNavigation({ hint }: { hint?: ReactNode }) {
  return h("span", { className: "app-navigation" },
    h(Button, { variant: "plain", className: "app-nav-button", type: "button", popoverTarget: "app-store-popover" }, "App"),
    hint,
    h(Popover, { id: "app-store-popover", className: "app-popover", "aria-labelledby": "app-popover-heading" },
      h("span", { className: "app-popover-icon", "aria-hidden": true }),
      h("div", { className: "app-popover-copy" },
        h("h2", { id: "app-popover-heading" }, "Keep Scripture close."),
        h("p", null, "A quiet reader. Ready offline."),
        h("a", { className: "app-popover-download", href: APP_STORE_URL }, "Get the app")),
      h(Button, { variant: "plain", className: "app-popover-close", type: "button", popoverTarget: "app-store-popover", popoverTargetAction: "hide", "aria-label": "Close app popover" }, "×")));
}
