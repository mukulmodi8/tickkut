"use client";
import { useState } from "react";

/** "I'm going!" story card after booking: Share opens the phone's share sheet with the picture (and the event link for
 *  public events); Save downloads the picture. Laptops without file sharing get the link copied instead. */
export default function GoingCard({ code, startsAt, title, isPublic }: { code: string; startsAt: string; title: string; isPublic: boolean }) {
  const src = `/e/${code}/going?at=${encodeURIComponent(startsAt)}`;
  const [note, setNote] = useState("");
  const flash = (t: string) => { setNote(t); setTimeout(() => setNote(""), 2500); };

  async function picture() {
    const blob = await (await fetch(src)).blob();
    return new File([blob], `tickkut-${code}-im-going.png`, { type: "image/png" });
  }

  async function share() {
    const url = isPublic ? new URL(`/e/${code}`, location.origin).toString() : undefined;
    try {
      const file = await picture();
      if (navigator.canShare?.({ files: [file] })) {
        await navigator.share({ files: [file], title, text: `I'm going to ${title}!${url ? ` ${url}` : ""}` });
      } else if (url && navigator.share) {
        await navigator.share({ title, text: `I'm going to ${title}!`, url });
      } else if (url) {
        await navigator.clipboard.writeText(url);
        flash("Link copied. Save the picture to post it.");
      } else {
        flash("Save the picture to post it.");
      }
    } catch { /* the person closed the share sheet */ }
  }

  async function save() {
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
    <section className="going panel" aria-label="Share that you are going">
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src={src} alt={`I'm going to ${title}`} width={1080} height={1920} />
      <div className="going-side">
        <h2>Tell your friends</h2>
        <p className="muted">Post it on your WhatsApp status or Instagram story. It shows the event, never your entry code.</p>
        <div className="going-acts">
          <button type="button" className="btn" onClick={share}>Share</button>
          <button type="button" className="btn ghost" onClick={save}>Save image</button>
        </div>
        {note && <p className="fine" role="status">{note}</p>}
      </div>
    </section>
  );
}
