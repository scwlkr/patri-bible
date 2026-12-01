import { useEffect, useRef, useState } from "react";
import { Button } from "../components/ui/button.ts";
import type { ProfileReadingPlace, ProfileReference } from "../local-profile.ts";
import { READING_PLACE_SLOTS } from "../reading-places.ts";
import { sameReadingPlaceChapter, type ReadingPlaceIntent, type ReadingPlaceUndo } from "../reading-place-mutations.ts";
import { profileReferenceOpenError, type ProfileReferenceOpenResult } from "../profile-reference-open.ts";

type Props = {
  places: readonly ProfileReadingPlace[];
  current: ProfileReference;
  bookNames: ReadonlyMap<string, string>;
  editionNames: ReadonlyMap<string, string>;
  prepare: (slot: number, before: ProfileReference | null, after: ProfileReference | null) => ReadingPlaceIntent | null;
  onChange: (intent: ReadingPlaceIntent) => Promise<boolean>;
  onOpen: (reference: ProfileReference) => Promise<ProfileReferenceOpenResult>;
  undo: ReadingPlaceUndo | null;
  onUndo: (id: string) => Promise<boolean>;
};
type Menu = { slot: number; reference: ProfileReference; move: ReadingPlaceIntent; remove: ReadingPlaceIntent; context: string };

function PlaceIcon({ occupied }: { occupied: boolean }) {
  return <svg viewBox="0 0 24 24" width="18" height="18" fill={occupied ? "currentColor" : "none"} stroke="currentColor" strokeWidth="1.8" aria-hidden="true">
    <path d="M6 3h12v18l-6-4-6 4z" />{!occupied ? <path d="M9 9h6m-3-3v6" /> : null}
  </svg>;
}

export function ReadingPlaceBar({ places, current, bookNames, editionNames, prepare, onChange, onOpen, undo, onUndo }: Props) {
  const root = useRef<HTMLDivElement>(null), menuRoot = useRef<HTMLDivElement>(null);
  const slotButtons = useRef(new Map<number, HTMLButtonElement>());
  const [menu, setMenu] = useState<Menu | null>(null), [busy, setBusy] = useState(false), [error, setError] = useState<string | null>(null);
  const busyRef = useRef(false);
  const touch = useRef<{ timer: ReturnType<typeof setTimeout>; x: number; y: number } | null>(null);
  const suppressClick = useRef(false);
  const context = JSON.stringify([current, places]), contextRef = useRef(context); contextRef.current = context;
  const chapter: ProfileReference = { translationID: current.translationID, target: { bookID: current.target.bookID, chapter: current.target.chapter } };
  const label = (reference: ProfileReference) => `${bookNames.get(reference.target.bookID) ?? reference.target.bookID} ${reference.target.chapter}${reference.target.verse === undefined ? "" : `:${reference.target.verse}${reference.target.endVerse === undefined ? "" : `–${reference.target.endVerse}`}`} · ${editionNames.get(reference.translationID) ?? reference.translationID}`;
  const stopHold = () => { if (touch.current) clearTimeout(touch.current.timer); touch.current = null; };
  const close = (focus = true) => { setMenu(null); if (focus && menu) slotButtons.current.get(menu.slot)?.focus(); };
  useEffect(() => { setMenu(null); stopHold(); }, [context]);
  useEffect(() => () => stopHold(), []);
  useEffect(() => {
    if (!menu) return;
    menuRoot.current?.querySelector<HTMLButtonElement>("button")?.focus();
    const outside = (event: PointerEvent) => { if (!root.current?.contains(event.target as Node)) setMenu(null); };
    const blur = () => { setMenu(null); stopHold(); };
    document.addEventListener("pointerdown", outside); window.addEventListener("blur", blur);
    return () => { document.removeEventListener("pointerdown", outside); window.removeEventListener("blur", blur); };
  }, [menu]);
  const showMenu = (slot: number, reference: ProfileReference) => {
    if (busyRef.current) return;
    stopHold();
    const move = prepare(slot, reference, chapter), remove = prepare(slot, reference, null);
    if (!move || !remove) { setError("This bookmark could not be verified. Your previous places are kept."); return; }
    setError(null); setMenu({ slot, reference: structuredClone(reference), move, remove, context });
  };
  const perform = async (slot: number, operation: () => Promise<boolean | void>) => {
    if (busyRef.current) return;
    busyRef.current = true; setBusy(true); setError(null); setMenu(null);
    try {
      if (await operation() === false) throw new Error("This bookmark could not be saved. Your previous places are kept. Try the action again.");
    } catch (cause) { setError(cause instanceof Error ? cause.message : "This bookmark could not be saved. Nothing was changed."); }
    finally {
      busyRef.current = false; setBusy(false);
      requestAnimationFrame(() => {
        const button = slotButtons.current.get(slot), focused = document.activeElement;
        if (button?.isConnected && (focused === document.body || focused === button)) button.focus();
      });
    }
  };
  const open = async (reference: ProfileReference) => {
    if (sameReadingPlaceChapter(reference, chapter)) return;
    const result = await onOpen(reference);
    if (result.kind !== "opened") throw new Error(profileReferenceOpenError(result));
  };
  return <div ref={root} className="reader-place-bar reading-places" role="group" aria-label="Temporary reading places" aria-busy={busy}>
    <div className="reader-place-icons">
      {READING_PLACE_SLOTS.map(({ slot, color, name }) => {
        const reference = places.find((item) => item.slot === slot)?.reference ?? null;
        const selected = reference && sameReadingPlaceChapter(reference, chapter);
        return <Button ref={(button) => { if (button) slotButtons.current.set(slot, button); else slotButtons.current.delete(slot); }}
          variant="plain" className="reader-place-icon" key={slot} data-highlight-color={color} data-occupied={Boolean(reference)}
          disabled={busy} aria-current={selected ? "location" : undefined} aria-haspopup={reference ? "menu" : undefined}
          aria-expanded={reference ? menu?.slot === slot : undefined}
          aria-label={`Reading place ${slot}, ${name}: ${reference ? label(reference) : `Empty, save ${label(chapter)}`}${selected ? ", current place" : ""}`}
          aria-description={reference ? "Tap to open. Hold, right click, or press Shift+F10 for bookmark actions." : undefined}
          onContextMenu={(event) => { if (reference) { event.preventDefault(); showMenu(slot, reference); } }}
          onKeyDown={(event) => { if (reference && (event.key === "ContextMenu" || event.key === "F10" && event.shiftKey)) { event.preventDefault(); showMenu(slot, reference); } }}
          onPointerDown={(event) => {
            stopHold(); suppressClick.current = false;
            if (reference && event.pointerType === "touch") touch.current = { x: event.clientX, y: event.clientY,
              timer: setTimeout(() => { suppressClick.current = true; showMenu(slot, reference); }, 500) };
          }}
          onPointerMove={(event) => { if (touch.current && Math.hypot(event.clientX - touch.current.x, event.clientY - touch.current.y) > 10) stopHold(); }}
          onPointerUp={stopHold} onPointerCancel={stopHold}
          onClick={() => {
            if (suppressClick.current) { suppressClick.current = false; return; }
            if (reference) void perform(slot, () => open(reference));
            else {
              const intent = prepare(slot, null, chapter);
              if (intent) void perform(slot, () => onChange(intent));
              else setError("This bookmark could not be saved. Your previous places are kept.");
            }
          }}><PlaceIcon occupied={Boolean(reference)} /><span>{slot}</span></Button>;
      })}
      {menu ? <div ref={menuRoot} className="reading-place-menu" role="menu" aria-label={`Place ${menu.slot} actions`} onKeyDown={(event) => {
        const buttons = Array.from(event.currentTarget.querySelectorAll<HTMLButtonElement>("button")), index = buttons.indexOf(document.activeElement as HTMLButtonElement);
        if (event.key === "Escape" || event.key === "Tab") { if (event.key === "Escape") event.preventDefault(); close(); }
        else if (["ArrowDown", "ArrowUp", "Home", "End"].includes(event.key)) {
          event.preventDefault(); buttons[event.key === "Home" ? 0 : event.key === "End" ? buttons.length - 1
            : (index + (event.key === "ArrowDown" ? 1 : -1) + buttons.length) % buttons.length]?.focus();
        }
      }}>
        <Button variant="plain" role="menuitem" onClick={() => { if (menu.context === contextRef.current) void perform(menu.slot, () => open(menu.reference)); }}>Go to {label(menu.reference)}</Button>
        <Button variant="plain" role="menuitem" onClick={() => {
          if (menu.context !== contextRef.current) return;
          if (sameReadingPlaceChapter(menu.reference, chapter)) close();
          else void perform(menu.slot, () => onChange(menu.move));
        }}>Move here ({label(chapter)})</Button>
        <Button variant="plain" role="menuitem" onClick={() => { if (menu.context === contextRef.current) void perform(menu.slot, () => onChange(menu.remove)); }}>Remove bookmark</Button>
      </div> : null}
    </div>
    {undo ? <div className="reading-place-undo" role="status">Place {undo.slot} {undo.after ? "moved" : "removed"}. <Button variant="plain" disabled={busy} onClick={() => void perform(undo.slot, () => onUndo(undo.id))}>Undo</Button></div> : null}
    {error ? <p role="alert">{error}</p> : null}
  </div>;
}
