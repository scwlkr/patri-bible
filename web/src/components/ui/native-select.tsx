import type { ComponentProps } from "react";
import { cn } from "../../lib/utils.ts";

export function NativeSelect({ className, ...props }: ComponentProps<"select">) {
  return <select data-slot="native-select" className={cn("pb-select", className)} {...props} />;
}
