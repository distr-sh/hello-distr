"use client";

import type { ThemeProviderProps } from "next-themes";

import { ThemeProvider } from "next-themes";

export function Providers({ children, ...themeProps }: ThemeProviderProps) {
  return <ThemeProvider {...themeProps}>{children}</ThemeProvider>;
}
