import { SITE } from "@/lib/site";
import { N, complaintTimes, contactLine, grievance } from "./shared";
import type { PolicyDoc } from "./types";

export const terms: PolicyDoc = {
  slug: "terms",
  title: "Attendee terms and conditions",
  short: "Attendee terms",
  sections: [
    { h: "About these terms", body: [`These terms apply when you book a place at a workshop or local event through ${N}. When you confirm a booking (by paying for a paid ticket, or tapping "Book for free" for a free one), you agree to these terms and to the cancellation policy, and you confirm you have read our privacy policy. All three are linked right where you confirm.`] },
    { h: "Who does what", body: [`${N} runs this website. It lists events and sells tickets. Every event is organised by an independent host. The host is responsible for the event itself: the venue, the activity, the safety of guests and what is promised on the event page. The host's name is shown on every event page.`] },
    { h: "How events are shown", body: [
      "Events are listed for the city you pick, with the soonest date first. Filters such as category or this weekend only narrow that list. Search matches the words you type against event titles, hosts, categories and areas.",
      `The "Featured" banner at the top of the home page shows up to four upcoming events, those by hosts we have checked first, then by date. Hosts cannot pay to be featured or to be listed higher, and ${N} does not sell its own events.`,
    ] },
    { h: "Booking and payment", body: [
      `Prices are set by the host and shown before you pay. For paid tickets ${N} adds a convenience fee per ticket. Its amount is shown next to the price on the event page and again at checkout, before you pay, together with the total. The fee belongs to ${N}, and ${N} pays the payment gateway's charges out of it. ${N} collects the payment on behalf of the host and passes their share on after the event. You pay online, on a secure Razorpay page. Your booking is confirmed once the payment goes through and your ticket shows as paid.`,
      `Your spots are held for ${SITE.holdMinutes} minutes so you can pay. If the payment is not completed in that time, the spots go back on sale.`,
    ] },
    { h: "Private and invite-only events", body: [
      "Some events are only open to people with the link, an invite code, or the host's approval. Do not share an invite link or code the host asked you to keep private.",
      `For events that need approval, the host may accept or decline your request. If you are accepted for a paid event, you have ${SITE.approvalPayHours} hours to pay, or the spot is released.`,
      "For events at a home or private venue, the full address is shown only on a confirmed ticket. Before that you see the area.",
    ] },
    { h: "Your ticket and entry", body: [
      "Tickets are delivered online, never by post. As soon as your payment goes through (or at once, for a free booking), your ticket appears in My bookings and on your ticket link, and we email it to you. If you cannot see it within an hour of paying, write to us with your payment details.",
      "Your ticket has a QR code and a short entry code. Show either at the entrance. A ticket admits the people it was booked for, once.",
      "Anyone who has your ticket link can see your ticket, so share it only with people you trust.",
      "Please arrive on time. Doors, start times and late entry are up to the host.",
      "If you cannot come, ask the host before the event whether someone else can use your place. Please do not resell tickets.",
    ] },
    { h: "Age limits and ID", body: ["Some events are only for people aged 18 or over, or for a stated age group. The event page says so. Hosts may ask for photo ID and may refuse entry, without a refund, if the age rule is not met. You must be 18 or older to create a Tickkut account. Someone under 18 can still come to an event that allows their age: a parent or guardian books the ticket from their own Tickkut account, and comes along or gives their permission. The parent or guardian is responsible for the young person at the event."] },
    { h: "Your behaviour", body: [
      "Treat the host, other guests and the venue with respect. No harassment, discrimination, violence, drugs or illegal items. Follow the host's and the venue's rules.",
      "A host may refuse entry, or ask you to leave, if your behaviour is unsafe or disruptive. You will not get a refund in that case.",
      "You are responsible for your belongings and for any damage you cause.",
    ] },
    { h: "Alcohol and house parties", body: ["We ask hosts not to serve alcohol at events listed here. If anything is offered, it must follow the law and the guest must be of legal age.", "At house parties, respect the home and the neighbours, keep noise down and leave on time."] },
    { h: "Health, safety and activities", body: ["Some events involve cooking, tools, walking or crowds. Tell the host in advance about allergies, health conditions or access needs. You take part at your own risk and should follow the host's safety instructions."] },
    { h: "Photos and recordings", body: ["Hosts may take photos or videos at an event and use them to promote it. If you do not want to appear, tell the host when you arrive."] },
    { h: "If the host cancels or changes the event", body: ["If a host cancels an event, or it does not take place as listed, we refund everything you paid, including the convenience fee, to the way you paid. If the date, time or place changes in a way that does not suit you, you can cancel for a full refund."] },
    { h: "If you cannot come", body: ["Paid tickets cannot be cancelled or refunded once booked, unless the host cancels or changes the event (see the cancellation policy). Free bookings can be cancelled any time from My bookings or your ticket link, so someone else gets your spot."] },
    { h: "No-shows", body: ["If you do not turn up, there is no refund, and the host may give your spot to someone else after the start."] },
    { h: "Things nobody controls", body: ["Weather, illness, venue problems and other events outside anyone's control can affect an event. The host will tell you as soon as they can and offer a new date or a refund of what you paid."] },
    { h: "Limits of our responsibility", body: ["We work to keep listings accurate, but events can change. As far as the law allows, we are not responsible for what happens at events run by hosts. Nothing here limits any right you have under the law, including your rights as a consumer."] },
    { h: "Complaints", body: [
      `If something goes wrong with a booking or an event, write to us${grievance}. ${complaintTimes} Our grievance officer's details are on the Contact page.`,
      `If a host did not hold the event, or refused you entry with a valid ticket, tell us as soon as you can, ideally within ${SITE.payoutDaysAfterEvent} days after the event, so we can look into it before the host is paid.`,
    ] },
    { h: "Law", body: ["These terms are governed by the laws of India."] },
    { h: "Contact", body: [contactLine] },
  ],
};
