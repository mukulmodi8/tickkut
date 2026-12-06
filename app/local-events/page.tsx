import type { Metadata } from "next";
import HomePage from "@/components/home/HomePage";
import { slugify } from "@/lib/seo";
import { SITE } from "@/lib/site";

// Shows the visitor's chosen city. Search engines get the city page instead.
export const metadata: Metadata = { title: "Local events", alternates: { canonical: `/${slugify(SITE.defaultCity)}/events` } };
export default function Page() {
  return <HomePage kind="event" />;
}
