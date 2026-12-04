import { contactLine, grievance } from "./shared";
import type { PolicyDoc } from "./types";

export const contact: PolicyDoc = {
  slug: "contact",
  title: "Contact us",
  short: "Contact",
  sections: [
    { h: "Get in touch", body: ["Questions, a problem with a booking, or a request to delete your information? We reply as soon as we can.", contactLine] },
    { h: "Complaints", body: [`For a complaint about a booking, an event or your personal information, write to us${grievance}. We confirm we have received it within 48 hours and aim to resolve it within one month.`] },
  ],
};
