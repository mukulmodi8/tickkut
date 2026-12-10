import { SITE } from "@/lib/site";

export const N = SITE.name;
export const contactLine = SITE.contactEmail
  ? `Write to us at ${SITE.contactEmail}.`
  : "Our contact email will be listed here before launch.";
export const grievance = ` at ${SITE.grievanceEmail}${SITE.grievanceOfficer ? ` (our grievance officer is ${SITE.grievanceOfficer})` : ""}`;
/** IT Rules 2021 timelines (stricter than the E-Commerce Rules' 48 hours / one month, so both are met). */
export const complaintTimes = "We confirm we have received your complaint within 24 hours and resolve it within 15 days.";
/** The convenience fee rule in words, for the host agreement only (guests see the rupee amount at checkout, not the rule). */
export const feeRule = `${SITE.feePercent}% of the ticket price, at least ₹${SITE.feeFloorRupees} and at most ₹${SITE.feeMaxRupees} (on very cheap tickets, ${SITE.feeCheapPercent}% of the price but never less than ₹${SITE.feeLowestRupees}; on tickets above ₹${SITE.feeAboveFromRupees.toLocaleString("en-IN")}, ₹${SITE.feeMaxRupees} plus ${SITE.feeAbovePercent}% of the part of the price above ₹${SITE.feeAboveFromRupees.toLocaleString("en-IN")})`;
