import { createElement as h, type ReactNode } from "react";
import { APP_STORE_URL } from "../../../app-store.ts";
import { Button } from "../ui/button.ts";
import { AppNavigation } from "./app-navigation.ts";
import { studioName } from "./studio-name.ts";

export function BrandLockup({ compact = false, linked = false }: { compact?: boolean; linked?: boolean }) {
  return h(linked ? "a" : "div", {
    className: `brand-lockup${compact ? " brand-lockup-compact" : ""}`,
    ...(linked ? { href: "/", "aria-label": "Patri Bible Reader" } : {}),
  }, h("span", { className: "brand-mark", "aria-hidden": true }), h("span", { className: "product" }, "Patri Bible"));
}

export function SkipLink({ target = "main" }: { target?: string }) {
  return h("a", { className: "skip-link", href: `#${target}` }, "Skip to content");
}

export function SiteHeader({ active, onRead, leadingAction, trailingAction, readerNavigation, appHint }: {
  active?: "read" | "blog" | "you";
  onRead?: () => void;
  leadingAction?: ReactNode;
  trailingAction?: ReactNode;
  readerNavigation?: ReactNode;
  appHint?: ReactNode;
}) {
  return h("header", { className: `site-header${trailingAction ? " site-header--reader" : ""}` },
    h("div", { className: "site-header-brand" }, leadingAction, h(BrandLockup, { compact: true, linked: !onRead })),
    h("nav", { className: "site-navigation", "aria-label": "Primary" },
      onRead
        ? h(Button, { variant: "plain", type: "button", "aria-current": active === "read" ? "page" : undefined, onClick: onRead }, "Read")
        : h("a", { href: "/", "aria-current": active === "read" ? "page" : undefined }, "Read"),
      h(AppNavigation, { hint: appHint }), readerNavigation),
    trailingAction);
}

export function SiteFooter({ children, className = "" }: { children?: ReactNode; className?: string }) {
  return h("footer", { className: `site-footer ${className}`.trim() },
    h("div", { className: "site-footer-chrome" },
      h("p", null, "Strength under the Word."),
      h("nav", { "aria-label": "Footer" },
        h("a", { href: "/" }, "Read Scripture"),
        h("a", { href: "https://patribible.com/privacy" }, "Privacy"),
        h("a", { href: "https://patribible.com/support" }, "Support"),
        h("a", { className: "reader-app-link", href: APP_STORE_URL }, "Get the app ", h("span", { "aria-hidden": true }, "↗")))),
    children,
    h("div", { className: "site-signature" },
      h("a", { className: "site-signature-name", href: "https://wlkr.si", "aria-label": "WLKR.SI" },
        h("svg", { viewBox: studioName.viewBox, width: 96, height: 24, fill: "currentColor", "aria-hidden": true }, h("path", { d: studioName.d }))),
      h("p", null, `©${new Date().getFullYear()} WLKR.SI · `,
        h("a", { href: "https://github.com/scwlkr/patri-bible" }, "GitHub"), " · ",
        h("a", { href: "https://x.com/wlkrsi" }, "X"))));
}
