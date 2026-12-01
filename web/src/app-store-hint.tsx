import { Button } from "./components/ui/button.ts";
import { useEffect, useState } from "react";

const preferenceKey = "patribible.app-store-hint.v1";

export function clearAppStoreHintPreference(): void {
  window.localStorage.removeItem(preferenceKey);
}

export function AppStoreHint() {
  const [visible, setVisible] = useState(false);

  useEffect(() => {
    if (!/iPhone/i.test(navigator.userAgent)) return;
    try {
      if (window.localStorage.getItem(preferenceKey)) return;
      window.localStorage.setItem(preferenceKey, "pending");
      window.localStorage.removeItem(preferenceKey);
    } catch { return; }
    const timer = window.setTimeout(() => {
      try {
        if (window.localStorage.getItem(preferenceKey)) return;
        window.localStorage.setItem(preferenceKey, "seen");
        setVisible(true);
      } catch { /* Leave App available when local preferences are blocked. */ }
    }, 30_000);
    return () => window.clearTimeout(timer);
  }, []);

  useEffect(() => {
    if (!visible) return;
    const timer = window.setTimeout(() => setVisible(false), 8_000);
    return () => window.clearTimeout(timer);
  }, [visible]);

  return visible ? <Button variant="plain" className="app-discovery-hint" type="button" aria-controls="app-store-popover" onClick={() => {
    document.getElementById("app-store-popover")?.showPopover();
    document.querySelector<HTMLButtonElement>(".app-nav-button")?.focus();
    setVisible(false);
  }}>
    Take Scripture with you.
  </Button> : null;
}
