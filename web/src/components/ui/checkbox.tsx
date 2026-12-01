import type { ComponentProps } from "react";
import { cn } from "../../lib/utils.ts";

export function Checkbox({ className, ...props }: Omit<ComponentProps<"input">, "type">) {
  return <input type="checkbox" data-slot="checkbox" className={cn("pb-checkbox", className)} {...props} />;
}
