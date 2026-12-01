import { createElement, type ComponentProps } from "react";

// Browser auto-popovers provide Escape, light dismissal and trigger focus return.
export function Popover(props: ComponentProps<"aside">) {
  return createElement("aside", { "data-slot": "popover", popover: "auto", ...props });
}
