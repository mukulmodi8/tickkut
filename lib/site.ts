// Site-wide settings that are not secrets.
// The fee, limits and day counts below are also in the database (app_settings), which is what actually charges and
// enforces them. Change both together; tests/settings-match.test.mjs fails if they drift apart.

export const SITE = {
  name: "Tickkut",
  /** the real site; the demo copy sets NEXT_PUBLIC_SITE_URL to its own address */
  url: process.env.NEXT_PUBLIC_SITE_URL?.replace(/\/+$/, "") || "https://tickkut.com",
  /** demo copy for showing hosts (NEXT_PUBLIC_DEMO=1): demo bar on every page, kept out of search engines */
  demo: process.env.NEXT_PUBLIC_DEMO === "1",
  tagline: "Workshops and local events, made easy to find and book.",
  /** the short line under the logo in the top bar */
  logoLine: "Book events near you!",
  /** cities open for events; the rest show as coming soon */
  liveCities: ["Jabalpur"],
  comingCities: ["Bhopal", "Indore", "Gwalior", "Ujjain"],
  defaultCity: "Jabalpur",
  /** convenience fee per paid ticket, paid by the guest on top of the host's price: feePercent of the price, at least
   *  feeFloorRupees and at most feeMaxRupees; on very cheap tickets the floor drops to feeCheapPercent of the price,
   *  but never below feeLowestRupees. Above feeAboveFromRupees the fee is feeMaxRupees + feeAbovePercent of the part
   *  of the price above it (so it never falls below 2% on expensive tickets). The host gets 100% of the price and pays
   *  no commission. */
  feePercent: 10,
  feeCheapPercent: 15,
  feeFloorRupees: 12,
  feeLowestRupees: 10,
  feeMaxRupees: 99,
  feeAboveFromRupees: 1000,
  feeAbovePercent: 3,
  payoutDaysAfterEvent: 2,
  /** minutes an unpaid checkout keeps its seats */
  holdMinutes: 15,
  /** unverified hosts: max upcoming events and max paid sales (rupees) */
  newHostEventLimit: 2,
  newHostSalesLimitRupees: 10000,
  /** guests can rate for this many days after the event */
  ratingDays: 14,
  /** host score shows once they have this many ratings */
  ratingMinShow: 3,
  /** quick tags a guest can tick when rating (up to 4); the same list as rating_tags() in the database */
  ratingTags: ["Well organised", "Friendly host", "Learned a lot", "Great venue", "Worth the price", "Would go again"],
  /** hosts can open their guest list this many days after the event */
  hostListDays: 14,
  /** guest names and contacts are removed this many days after the event */
  personalDataDays: 90,
  /** interest without the consent tick is deleted this many days after the date is announced */
  interestKeepDays: 30,
  /** approval events: guests pay within this many hours of approval or the spot is released */
  approvalPayHours: 24,
  /** the "similar events" tick under I'm interested: exact words and version are saved with each record (DPDP consent proof) */
  interestConsentText: "Also tell me about similar events in my city",
  interestConsentVersion: "2026-12-04",
  /** saved with every booking: the attendee terms the guest agreed to (change when the terms change) */
  termsVersion: "2026-12-10",
  /** SMS codes need an SMS provider + DLT registration (not set up). Off: no phone sign-in, hosts type a phone number
   *  the owner checks by hand. Turn on only together with the old hosts_apply policy (see 20261216000000_hosts_without_sms.sql). */
  smsOn: false,
  contactEmail: "hello@tickkut.com", // also switches on "Mail us" for coming-soon cities
  /** Shown on the Contact page (Consumer Protection (E-Commerce) Rules 2020 and IT Rules 2021). Fill in before launch:
   *  each line shows once it is set. */
  legalName: "Tickkut",
  businessAddress: "", // full postal address of the business
  supportPhone: "", // public customer-care number, e.g. "+91 98XXX XXXXX"
  grievanceOfficer: "", // name of the grievance officer
  grievancePhone: "", // grievance officer's phone (can be the same as supportPhone)
  grievanceEmail: "grievance@tickkut.com",
  policiesUpdated: "December 2026",
} as const;

export const CITY_COOKIE = "tk_city";

export function isLiveCity(city: string) {
  return (SITE.liveCities as readonly string[]).includes(city);
}

/** Shown under the enquiry form and saved with each enquiry (DPDP: what the details are used for). */
export const ENQUIRY_CONSENT = "We use these details only to reply to you about listing on Tickkut, and delete them after a year.";

/** The convenience fee for one ticket, in paise: the same rule as the database's fee_for_price() (whole rupees). Shown on the
 *  event page so the fee is not hidden until checkout ("drip pricing", CCPA dark patterns guidelines 2023). The database's
 *  amount is what is charged; it adds Razorpay's cut on top only if gateway_fee_percent is set above 0. */
export function feePaise(price: number) {
  if (price <= 0) return 0;
  const base = Math.min(SITE.feeMaxRupees * 100, Math.max(price * SITE.feePercent / 100,
    Math.min(SITE.feeFloorRupees * 100, Math.max(SITE.feeLowestRupees * 100, price * SITE.feeCheapPercent / 100))));
  const above = Math.max(0, price - SITE.feeAboveFromRupees * 100) * SITE.feeAbovePercent / 100;
  return Math.round((base + above) / 100) * 100;
}
