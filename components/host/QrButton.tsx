"use client";
import { useRef, useState } from "react";

/** "QR code" button on the host dashboard: opens the event's "Scan to book" poster with Share and Download. */
export default function QrButton({ code, title }: { code: string; title: string }) {
  const box = useRef<HTMLDialogElement>(null);
  const [note, setNote] = useState("");
  const src = `/e/${code}/qr`;
  const flash = (t: string) => { setNote(t); setTimeout(() => setNote(""), 2500); };

  async function picture() {
    const blob = await (await fetch(src)).blob();
    return new File([blob], `tickkut-${code}-qr.png`, { type: "image/png" });
  }

  async function share() {
    const url = new URL(`/e/${code}`, location.origin).toString();
    try {
      const file = await picture();
      if (navigator.canShare?.({ files: [file] })) await navigator.share({ files: [file], title, text: `Book ${title} on Tickkut: ${url}` });
      else if (navigator.share) await navigator.share({ title, url });
      else { await navigator.clipboard.writeText(url); flash("Link copied."); }
    } catch { /* the host closed the share sheet */ }
  }

  async function download() {
    try {
      const file = await picture();
      const a = document.createElement("a");
      a.href = URL.createObjectURL(file);
      a.download = file.name;
      a.click();
      setTimeout(() => URL.revokeObjectURL(a.href), 5000);
      flash("Saved to your downloads.");
    } catch { flash("Could not save the picture. Try again."); }
  }

  return (
    <>
      <button type="button" className="btn small ghost" onClick={() => box.current?.showModal()}>QR code</button>
      <dialog ref={box} className="qr-box panel" aria-label={`QR code for ${title}`} onClick={(e) => { if (e.target === box.current) box.current.close(); }}>
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src={src} alt={`Scan to book ${title}`} width={1080} height={1350} loading="lazy" />
        <p className="muted fine">Print it on posters and standees, or share it. Scanning opens this event on Tickkut.</p>
        <div className="qr-acts">
          <button type="button" className="btn" onClick={share}>Share</button>
          <button type="button" className="btn ghost" onClick={download}>Download</button>
          <button type="button" className="btn ghost" onClick={() => box.current?.close()}>Close</button>
        </div>
        {note && <p className="fine" role="status">{note}</p>}
      </dialog>
    </>
  );
}
