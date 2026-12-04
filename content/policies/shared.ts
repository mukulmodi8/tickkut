import { SITE } from "@/lib/site";

export const N = SITE.name;
export const contactLine = SITE.contactEmail
  ? `Write to us at ${SITE.contactEmail}.`
  : "Our contact email will be listed here before launch.";
export const grievance = SITE.grievanceOfficer ? ` (our grievance officer is ${SITE.grievanceOfficer})` : "";
export const fee = `₹${SITE.bookingFeeRupees}`;
