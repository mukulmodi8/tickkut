import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";
import { POLICIES, policyBySlug } from "@/content/policies";
import { SITE } from "@/lib/site";

type Props = { params: Promise<{ doc: string }> };

export const dynamicParams = false;
export function generateStaticParams() {
  return POLICIES.map((p) => ({ doc: p.slug }));
}

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const d = policyBySlug((await params).doc);
  return d ? { title: d.title, alternates: { canonical: `/policies/${d.slug}` } } : {};
}

export default async function Page({ params }: Props) {
  const doc = policyBySlug((await params).doc);
  if (!doc) notFound();
  return (
    <article className="wrap policy">
      <nav className="policy-nav" aria-label="Other policies">
        {POLICIES.filter((p) => p.slug !== "host-terms" || doc.slug === "host-terms").map((p) => (
          <Link key={p.slug} href={`/policies/${p.slug}`} className="chip" aria-current={p.slug === doc.slug ? "page" : undefined}
            style={p.slug === doc.slug ? { background: "var(--brand)", color: "var(--brand-ink)", borderColor: "var(--brand)" } : undefined}>{p.short}</Link>
        ))}
      </nav>
      <h1>{doc.title}</h1>
      {doc.slug !== "contact" && <p className="muted">Last updated: {SITE.policiesUpdated}</p>}
      {doc.sections.map((s) => (
        <section key={s.h} id={s.id}>
          <h2>{s.h}</h2>
          {s.body.map((b, i) => typeof b === "string"
            ? <p key={i}>{b}</p>
            : <ul key={i}>{b.list.map((li) => <li key={li}>{li}</li>)}</ul>)}
        </section>
      ))}
    </article>
  );
}
