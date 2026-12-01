import { NativeSelect } from "../components/ui/native-select.tsx";
import type { ReaderPresentation, ReaderPresentationChange } from "../reader-state.ts";
import { Disclosure } from "../components/ui/disclosure.tsx";

export function PresentationSettings({ presentation, onPresentationChange, panel = false, disabled = false }: {
  presentation: ReaderPresentation;
  onPresentationChange: (change: ReaderPresentationChange) => void;
  panel?: boolean;
  disabled?: boolean;
}) {
  return (
      <fieldset className={`${panel ? "reader-panel " : ""}presentation-controls`} disabled={disabled}>
        <legend>Presentation Styling</legend>
        <label>
          <span>Text size</span>
          <NativeSelect
            value={presentation.textSize}
            onChange={(event) => onPresentationChange({
              field: "textSize",
              value: event.target.value as ReaderPresentation["textSize"],
            })}
          >
            <option value="small">Small</option>
            <option value="standard">Standard</option>
            <option value="large">Large</option>
          </NativeSelect>
        </label>
        <label>
          <span>Type treatment</span>
          <NativeSelect
            value={presentation.typeTreatment}
            onChange={(event) => onPresentationChange({
              field: "typeTreatment",
              value: event.target.value as ReaderPresentation["typeTreatment"],
            })}
          >
            <option value="serif">Scripture serif</option>
            <option value="system">System</option>
          </NativeSelect>
        </label>
        <label>
          <span>Line spacing</span>
          <NativeSelect
            value={presentation.lineSpacing}
            onChange={(event) => onPresentationChange({
              field: "lineSpacing",
              value: event.target.value as ReaderPresentation["lineSpacing"],
            })}
          >
            <option value="compact">Compact</option>
            <option value="standard">Standard</option>
            <option value="relaxed">Relaxed</option>
          </NativeSelect>
        </label>
        <label>
          <span>Reading measure</span>
          <NativeSelect
            value={presentation.readingMeasure}
            onChange={(event) => onPresentationChange({
              field: "readingMeasure",
              value: event.target.value as ReaderPresentation["readingMeasure"],
            })}
          >
            <option value="focused">Focused</option>
            <option value="standard">Standard</option>
            <option value="wide">Wide</option>
          </NativeSelect>
        </label>
        <label>
          <span>Appearance</span>
          <NativeSelect
            value={presentation.appearance}
            onChange={(event) => onPresentationChange({
              field: "appearance",
              value: event.target.value as ReaderPresentation["appearance"],
            })}
          >
            <option value="light">Light</option>
            <option value="paper">Paper</option>
            <option value="dark">Dark</option>
          </NativeSelect>
        </label>
      </fieldset>
  );
}

export function ReadingPreferences(props: Parameters<typeof PresentationSettings>[0]) {
  return <Disclosure closeOnFocusLeave>
    <summary><span className="toolbar-display-icon" aria-hidden="true">Aa</span><span className="visually-hidden">Display</span></summary>
    <PresentationSettings {...props} panel />
  </Disclosure>;
}
