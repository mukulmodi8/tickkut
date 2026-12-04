import Link from "next/link";

export default function NotFound() {
  return (
    <section className="wrap empty">
      <h1 style={{ color: "var(--ink)" }}>Page not found</h1>
      <p>This page does not exist, or the event is no longer listed.</p>
      <p><Link className="btn" href="/">Back to explore</Link></p>
    </section>
  );
}
