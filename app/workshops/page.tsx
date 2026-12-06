import type { Metadata } from "next";
import HomePage from "@/components/home/HomePage";
import { slugify } from "@/lib/seo";
import { SITE } from "@/lib/site";

// Shows the visitor's chosen city. Search engines get the city page instead.
export const metadata: Metadata = { title: "Workshops", alternates: { canonical: `/${slugify(SITE.defaultCity)}/workshops` } };
export default function Page() {
  return <HomePage kind="workshop" />;
}
