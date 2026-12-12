"use client";
import { useRouter } from "next/navigation";
import EnquiryForm from "@/components/EnquiryForm";
import { useRef, useState } from "react";
import { CITY_COOKIE, SITE } from "@/lib/site";

const PIN = <svg viewBox="0 0 24 24" width="15" height="15" fill="currentColor" aria-hidden="true"><path d="M12 2a7 7 0 0 0-7 7c0 5 7 13 7 13s7-8 7-13a7 7 0 0 0-7-7zm0 9.5A2.5 2.5 0 1 1 12 6.5a2.5 2.5 0 0 1 0 5z" /></svg>;

/** City button in the header. The choice is kept in a cookie so the server can show that city's events.
 *  Cities that are not live yet do not switch: they ask hosts there to text us instead. */
export default function CityPicker({ city }: { city: string }) {
  const dlg = useRef<HTMLDialogElement>(null);
  const router = useRouter();
  const [soon, setSoon] = useState<string | null>(null);
  const close = () => { dlg.current?.close(); setSoon(null); };

  const choose = (c: string) => {
    document.cookie = `${CITY_COOKIE}=${encodeURIComponent(c)}; path=/; max-age=${60 * 60 * 24 * 365}; samesite=lax`;
    close();
    router.refresh();
  };

  return (
    <>
      <button type="button" className="city-btn" onClick={() => dlg.current?.showModal()} aria-haspopup="dialog">
        {PIN}<span className="city-now">{city}<small><i />Live</small></span>
      </button>
      <dialog ref={dlg} className="city-dialog" aria-labelledby="city-title" onClick={(e) => e.target === dlg.current && close()} onClose={() => setSoon(null)}>
        {soon ? (
          <div className="in">
            <h2 id="city-title">Coming soon to {soon}</h2>
            <p>Tickkut is not live in {soon} yet. Do you run workshops or events there? Tell us below and we will help you list them, and open {soon} sooner.</p>
            <EnquiryForm key={soon} city={soon} />
            <button type="button" className="linkbtn" onClick={() => setSoon(null)}>Back to cities</button>
          </div>
        ) : (
        <div className="in">
          <h2 id="city-title">Pick your city</h2>
          <p className="muted">We show events happening in the city you pick.</p>
          <div className="city-list">
            {SITE.liveCities.map((c) => (
              <button key={c} type="button" onClick={() => choose(c)} aria-current={c === city}>{c}<small>Live now</small></button>
            ))}
            {SITE.comingCities.map((c) => (
              <button key={c} type="button" onClick={() => setSoon(c)}>{c}<small>Coming soon</small></button>
            ))}
          </div>
          <button type="button" className="btn ghost small" onClick={close}>Close</button>
        </div>
        )}
      </dialog>
    </>
  );
}
