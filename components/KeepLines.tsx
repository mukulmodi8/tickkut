import { Fragment } from "react";

/** Host-written text shown as typed: line breaks and blank lines kept (.keep-lines), "**bold**" shown in bold and
 *  "- " / "* " at the start of a line shown as a bullet, the way text pasted from WhatsApp or ChatGPT looks.
 *  Everything stays plain React text, so nothing a host types can become HTML. */
export default function KeepLines({ text, className = "" }: { text: string; className?: string }) {
  const lines = text.replace(/[ \t]+$/gm, "").replace(/^[ \t]*[-*][ \t]+/gm, "• ").split("\n");
  return (
    <p className={`keep-lines ${className}`.trim()}>
      {lines.map((line, i) => (
        <Fragment key={i}>
          {i > 0 && "\n"}
          {line.split(/\*\*(.+?)\*\*/g).map((part, j) => (j % 2 ? <b key={j}>{part}</b> : part))}
        </Fragment>
      ))}
    </p>
  );
}
