import type { Metadata } from "next";
import HomePage from "@/components/home/HomePage";
import { ldJson, organizationLd } from "@/lib/seo";
import { SITE } from "@/lib/site";

export const metadata: Metadata = {
  title: { absolute: `Workshops & Events in ${SITE.defaultCity} · Tickkut` },
  description: `Find and book workshops, classes and local events in ${SITE.defaultCity}, run by local hosts. Or host your own.`,
  alternates: { canonical: "/" },
};

export default function Page() {
  return (
    <>
      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: ldJson(organizationLd()) }} />
      <HomePage />
    </>
  );
}
