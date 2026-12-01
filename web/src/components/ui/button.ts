import { createElement, type ComponentProps } from "react";
import { cva, type VariantProps } from "class-variance-authority";
import { cn } from "../../lib/utils.ts";

export const buttonVariants = cva("pb-button", {
  variants: {
    variant: {
      outline: "pb-button--outline",
      plain: "pb-button--plain",
      surface: "pb-button--surface",
      navigation: "pb-button--navigation",
      result: "pb-button--result",
    },
    size: { default: "", icon: "shrink-0" },
  },
  defaultVariants: { variant: "outline", size: "default" },
});

type ButtonProps = ComponentProps<"button"> & VariantProps<typeof buttonVariants>;

export function Button({ className, variant, size, ...props }: ButtonProps) {
  return createElement("button", { "data-slot": "button", className: cn(buttonVariants({ variant, size }), className), ...props });
}
