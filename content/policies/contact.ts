import { SITE } from "@/lib/site";
import { N, complaintTimes, contactLine } from "./shared";
import type { PolicyDoc } from "./types";

// Business and grievance officer details: Consumer Protection (E-Commerce) Rules 2020 and IT Rules 2021.
// Each line shows once it is filled in lib/site.ts.
const where = SITE.businessAddress || "Jabalpur, Madhya Pradesh, India";
const email = SITE.contactEmail ? `Email: ${SITE.contactEmail}` : "";

export const contact: PolicyDoc = {
  slug: "contact",
  title: "Contact us",
  short: "Contact",
  sections: [
    { h: "Get in touch", body: ["Questions, a problem with a booking, or a request to delete your information? We reply as soon as we can.", contactLine] },
    { h: `Who runs ${N}`, id: "business", body: [{ list: [
      `Name: ${SITE.legalName}`,
      `Address: ${where}`,
      ...(SITE.supportPhone ? [`Customer care: ${SITE.supportPhone}`] : []),
      ...(email ? [email] : []),
    ] }] },
    { h: "Grievance officer", id: "grievance", body: [
      `For a complaint about a booking, an event, a listing or your personal information, write to our grievance officer. ${complaintTimes}`,
      { list: [
        ...(SITE.grievanceOfficer ? [`Name: ${SITE.grievanceOfficer}, Grievance Officer, ${SITE.legalName}`] : []),
        ...(SITE.grievancePhone ? [`Phone: ${SITE.grievancePhone}`] : []),
        `Email: ${SITE.grievanceEmail}`,
        `Address: ${where}`,
      ] },
      "Please include your booking or event link, what happened, and how we can reach you.",
    ] },
  ],
};
