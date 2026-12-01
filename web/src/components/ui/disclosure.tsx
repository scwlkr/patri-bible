import { useEffect, useRef, type ComponentProps } from "react";

// Keep native summary activation, tab order and the Reader's focus-leave behavior.
export function Disclosure({ closeOnFocusLeave = false, dismissible = true, ...props }: ComponentProps<"details"> & {
  closeOnFocusLeave?: boolean;
  dismissible?: boolean;
}) {
  const ref = useRef<HTMLDetailsElement>(null);
  useEffect(() => {
    if (!dismissible) return;
    const dismissOutside = (event: PointerEvent) => {
      const details = ref.current;
      if (details?.open && event.target instanceof Node && !details.contains(event.target)) {
        details.open = false;
      }
    };
    document.addEventListener("pointerdown", dismissOutside);
    return () => document.removeEventListener("pointerdown", dismissOutside);
  }, [dismissible]);
  return <details data-slot="disclosure" ref={ref} {...props} onBlur={(event) => {
    props.onBlur?.(event);
    const nextTarget = event.relatedTarget;
    // Safari pointer clicks can blur without focusing the clicked button.
    if (dismissible && closeOnFocusLeave && nextTarget instanceof Node && !event.currentTarget.contains(nextTarget)) {
      event.currentTarget.open = false;
    }
  }} onKeyDown={(event) => {
    props.onKeyDown?.(event);
    if (!dismissible || event.defaultPrevented || event.key !== "Escape" || !event.currentTarget.open) return;
    event.preventDefault();
    event.stopPropagation();
    event.currentTarget.open = false;
    event.currentTarget.querySelector("summary")?.focus();
  }} />;
}
