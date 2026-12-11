import { SITE } from "@/lib/site";
import { N, contactLine } from "./shared";
import type { PolicyDoc } from "./types";

export const privacy: PolicyDoc = {
  slug: "privacy",
  title: "Privacy policy",
  short: "Privacy",
  sections: [
    { h: "How you sign in", body: [
      (SITE.smsOn ? "You can sign in with Google, with your mobile number and a one-time code sent by SMS, or with a one-time code sent to your email." : "You can sign in with Google, or with a one-time code sent to your email.") + " If you use Google, we receive your name and email address from Google; we do not see your Google password. You can link a phone number and a Google account to the same account.",
      SITE.smsOn ? "Hosts must also verify a mobile number." : "Hosts also give us a mobile number, which only Tickkut sees, so we can check who they are and reach them about their events.",
    ] },
    { h: "What we collect", body: [
      "When you book we collect your name, your email, your mobile number and the details of your booking. We ask for your mobile number on the booking form so the host can reach you about the event; we remember it for your next booking, and it is never used to sign in.",
      "If you host, we collect your name, mobile number, email and the event details you enter. Payout details (UPI ID or bank account and PAN) are shared with Razorpay, our payment partner, only to verify your account and pay you.",
      "If you rate a host after an event, your stars, your words and your first name with the first letter of your surname are shown publicly. Your phone number and email are never shown.",
      "If you report an event, we keep your report so we can contact you about it. The host is not told who reported.",
      "We keep plain daily totals of how the site is used, for example how many people opened an event. These totals hold no names or numbers and cannot be tied to you.",
    ] },
    { h: `"I'm interested" list`, body: [
      `If you tap "I'm interested" on an event that is coming soon, we keep your name, your mobile number or email, the event, your city and the time you tapped, so we can tell you when the date is announced.`,
      `Under the button there is a tick box: "Also tell me about similar events in my city". It is not ticked for you. If you leave it unticked, we use your details only for that one event and delete them ${SITE.interestKeepDays} days after the date is announced. If you tick it, we keep them to tell you about similar events in your city until you tap "Stop messages" in any message we send.`,
      "Hosts see only how many people are interested, never who.",
    ] },
    { h: "Why we use it", body: ["To sell and show your tickets, send the host your attendee details before the event, let the host check you in and contact you about changes, send you ticket and event emails or texts, and handle refunds and complaints."] },
    { h: "Who can see it", body: [
      "The host of an event sees your name, your mobile number, your email, how many tickets you booked and the ticket types. At the door, only the last four digits of your number are shown. Hosts are asked to use your details only for that event and to delete them afterwards.",
      "We do not sell your information.",
      "Tickkut accounts are for people aged 18 or over. We do not knowingly collect information about children. If you think a child has made an account, write to us and we will delete it.",
    ] },
    { h: "Where it is kept and for how long", body: [
      "Your account and bookings are stored in India (Mumbai) with our database provider, Supabase, and the site is served by Vercel from its Mumbai region. Both act on our instructions.",
      `Your name and contact details on a booking are removed about ${SITE.personalDataDays} days after the event. We keep only the booking record, such as the event, the amount and whether it was paid, for our accounts. Hosts can open their guest list for ${SITE.hostListDays} days after the event.`,
      "You can ask us to delete your account and information at any time (see Contact).",
    ] },
    { h: "Other services", body: ["Payments are handled by Razorpay on its own secure page. Razorpay collects your card, UPI or bank details under its own privacy policy; we never see them. Booking emails are sent by Resend, and sign-in codes by Supabase; both act for us. If you sign in with Google, Google tells us your name and email address under its own privacy policy."] },
    { h: "Your rights", body: ["Under India's Digital Personal Data Protection Act you can ask what we hold about you, ask us to correct or delete it, and withdraw consent you gave (for example to event news). Withdrawing consent does not affect tickets you already have.", "Write to our grievance officer first (see Contact); we reply within the times given there."] },
    { h: "Cookies", body: ["We use only the cookies the site needs to work: one keeps you signed in, one remembers the city you picked. We do not use advertising or tracking cookies, and we do not show ads."] },
    { h: "Security", body: ["We take sensible steps to protect your information. No website can promise perfect security."] },
    { h: "Contact", body: [`Questions about your data, or a request to delete it? ${contactLine}`, `${N} is run from Jabalpur, Madhya Pradesh, India.`] },
  ],
};
