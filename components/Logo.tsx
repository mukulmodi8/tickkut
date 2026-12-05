import Link from "next/link";
import Pouch from "./Pouch";

/** Pouch + "tickkut" wordmark ("kut" in yellow, no divider line: it made people read "tick koot"). "header" sits on maroon (white purse); "footer" swaps purse with the colour scheme. */
export default function Logo({ place = "header" }: { place?: "header" | "footer" }) {
  return (
    <Link href="/" className={`logo logo-${place}`} aria-label="Tickkut home">
      {place === "header" ? (
        <Pouch variant="white" className="pouch" />
      ) : (
        <>
          <Pouch variant="pink" className="pouch on-light" />
          <Pouch variant="white" className="pouch on-dark" />
        </>
      )}
      <span className="wordmark" aria-hidden="true">tick<b>kut</b></span>
    </Link>
  );
}
