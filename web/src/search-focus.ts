export interface FocusTarget {
  focus(): void;
}

export async function activateSearchResult<T>(
  target: T,
  navigate: (target: T) => Promise<boolean>,
  requestPassageHeadingFocus: () => void,
): Promise<boolean> {
  const didOpen = await navigate(target);
  if (didOpen) requestPassageHeadingFocus();
  return didOpen;
}

export function fulfillFocusRequest(target: FocusTarget | null): boolean {
  if (!target) return false;
  target.focus();
  return true;
}
