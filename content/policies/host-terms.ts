import { SITE } from "@/lib/site";
import { N, contactLine, feeRule } from "./shared";
import type { PolicyDoc } from "./types";

export const hostTerms: PolicyDoc = {
  slug: "host-terms",
  title: "Host agreement (terms and conditions)",
  short: "Host agreement",
  sections: [
    { h: "About these terms", body: [`These terms apply when you sign up as a host or publish an event on ${N}. You agree to them by ticking the box when you sign up or publish. Our attendee terms, cancellation policy and privacy policy also apply. If you sign up for a business or a group, you confirm that you are allowed to agree for them.`] },
    { h: "Who does what", body: [
      `${N} runs the website. We list your event, sell tickets, collect the guests' payments on your behalf and pass your share on to you.`,
      `You are the organiser of your event and are responsible for running it: the venue, the activity, the safety of your guests and everything promised on your event page. ${N} is not the organiser of your event, not your partner in it and not your employer.`,
    ] },
    { h: "Your host account", body: [
      "You must be 18 or older to host on " + N + ". Under 18? A parent or guardian can host for you, using their own account: they sign up as the host, give their own mobile number and bank details, and are responsible for the event. The host name can still be your own brand.",
      (SITE.smsOn
        ? "You can sign in with Google, your mobile number or an email code, but every host must verify a mobile number."
        : `You can sign in with Google or an email code. Every host gives us a mobile number, and we call or message you on it before we verify your host profile.`) + " Keep your phone and your codes to yourself: anything done from your host login counts as done by you.",
      `Give us true details (your name, email and city) and keep them up to date. We check every new host and may ask for ID or proof of your business. Until we have verified you, your events are not shown to guests and you can get up to ${SITE.newHostEventLimit} upcoming events ready. Once we verify you, they go live.`,
    ] },
    { h: "Your event page", body: [
      "Make sure everything on your event page is correct and stays up to date: title, date, start time, duration, venue and area, price, number of spots, what is included and age limits. Do not sell more spots than you can host.",
      `Only upload posters and photos that you own or have permission to use. You allow us to show your event details and pictures on ${N} and when we share or promote your event.`,
    ] },
    { h: "Who can see your event", body: [
      "You choose a privacy level for each event. Public events are listed on the home page, in search and on your host page. Link-only events are hidden from all of those and can be booked only through their link, with an optional invite code. Approval events let guests request to join; you approve or decline each request.",
      `Private events follow the same rules as public ones: the same fee, the new-host limits, ratings that count towards your public score, and reports.`,
    ] },
    { h: "What you cannot list", body: [
      "You may not list, or put in an event's text or photos:",
      { list: [
        "anything illegal, or events you do not have permission to run;",
        "gambling, betting, money schemes or multi-level marketing;",
        "obscene or pornographic content, anything that invades someone's privacy (including their body), or anything harmful to children;",
        "events built around alcohol, or with drugs;",
        "anything hateful, harassing, or that insults or discriminates on the basis of religion, caste, race, gender or similar;",
        "anything that encourages violence or money laundering, or threatens the unity, integrity, defence, security or sovereignty of India, public order or friendly relations with other countries;",
        "pretending to be another person, brand or organisation, or tickets for someone else's event without their permission;",
        "photos, music, names or logos you do not have the rights to (copyright or trademark);",
        "anything you know to be false or misleading, or that is unsafe;",
        "links, files or code meant to harm devices or steal information.",
      ] },
      "We may refuse an event, pause its ticket sales or take it down if we believe it breaks these terms or is unsafe. Where we can, we will tell you why.",
    ] },
    { h: "Venue, permissions and safety", body: [
      "You arrange the venue and any permission, licence, police or local authority approval and insurance your event needs. Plan for safety: enough space, clear exits, first aid, enough helpers, and clear instructions for anything risky.",
      `Follow the age limits on your event page and check ID where needed. Do not serve alcohol at events listed on ${N}.`,
    ] },
    { h: "Prices, the convenience fee and your payout", body: [
      `You set your ticket price. Guests pay online through ${N}, on a secure Razorpay page. Guests also pay a convenience fee on each paid ticket: ${feeRule}. The convenience fee belongs to ${N} and is not taken out of your price.`,
      `You receive 100% of your ticket price, paid to your bank account about ${SITE.payoutDaysAfterEvent} days after your event. Guests pay Tickkut a separate convenience fee on top of your price; the payment gateway's charges are paid by Tickkut, so they never come out of your share. We charge hosts no commission at the moment.`,
      `Do not ask guests to pay you again, or pay you outside ${N}, for a ticket they booked here, and do not charge anything at the door that is not on your event page.`,
      "We may change our fees. We will tell you at least 14 days before, and the change applies only to events you publish after that.",
    ] },
    { h: "Tickets are final for guests", body: [`Paid tickets on ${N} cannot be cancelled or refunded by guests, so you keep your share even if a guest does not come. Guests can cancel free bookings to free the spot.`] },
    { h: "If you cancel or change your event", body: [
      "Tell us and your guests as soon as you know. If you cancel, or the event does not happen as listed, every guest gets a full refund, convenience fee included. The ticket refunds come out of your share, and you also pay " + N + " the convenience fees we refund to your guests. The one exception: if the event is called off by something nobody could control, such as a flood, storm, earthquake, curfew or a government order, " + N + " covers the convenience fees and you pay back only the ticket price.",
      "The same applies if you change the date, time or place and a guest says the new plan does not suit them, or if you turn away a guest who has a valid ticket: that guest gets a full refund, and you pay the ticket price and the convenience fee.",
      "If a refund is due after your share has already been paid to you, you agree to pay it back within 7 days. We may also take it from your future payouts.",
    ] },
    { h: "Complaints and proof that your event happened", body: [
      "If guests tell us that an event did not happen, that they were refused entry with a valid ticket, or that it was very different from the event page, we may hold your payout for that event while we look into it.",
      `We will ask you for proof, such as the ${N} check-in records, photos or videos, or your messages to guests. Please reply within 48 hours. We will look at both sides fairly before we decide.`,
    ] },
    { h: "Entry and check-in", body: [`Let in everyone who shows a valid ${N} ticket (the QR code or the entry code) for that session, up to the number of people booked. Use the door check-in so there is a record.`] },
    { h: "Guest information", body: [
      `We share your guests' names and contact details with you only so you can run that event. Guests who signed in with Google and have not added a phone number appear with their name and email instead of a mobile number. Do not use guest details for marketing unless a guest has separately agreed, never sell or pass them on, keep them safe and delete them after the event. Your guest list stays open to you for ${SITE.hostListDays} days after the event.`,
      `For events that are not on sale yet, you see only how many people tapped "I'm interested", never who they are.`,
    ] },
    { h: "Taxes", body: ["You are responsible for the tax on your income from your events, and for GST if you are registered or required to be. If the law requires us to deduct tax (such as TDS or TCS) from your payout, we will do so and give you the certificate."] },
    { h: "Payment disputes and fraud", body: [`If a guest disputes a payment with their bank and the reason is your event, the amount may be taken from your share. Fake bookings, using ${N} to move money, or any other fraud ends your host account, and we may report it.`] },
    { h: "Ratings, reports and your public name", body: [
      `Guests who booked your event can rate you from 1 to 5 stars and write a short review after it ends, for ${SITE.ratingDays} days. Your score is shown once you have ${SITE.ratingMinShow} ratings. You can reply once to each rating, in public. We may hide reviews that are abusive, off-topic or fake, but we do not hide honest negative reviews.`,
      "Your events always show the public name of your host account, so your ratings always sit next to your own name.",
      `Never ask guests to pay you outside ${N}. Guests can report it, and doing it can end your host account.`,
    ] },
    { h: "Stopping, pausing or closing", body: ["You can stop hosting at any time: take down your upcoming events (guests are refunded as described above) and tell us. We may pause or close your host account if you break these terms, receive repeated serious complaints, or for safety or fraud reasons."] },
    { h: "Limits of our responsibility", body: [`As far as the law allows, we are not responsible for what happens at your event or for lost business, and our total responsibility to you is limited to the fees ${N} earned from your events in the 12 months before the claim.`] },
    { h: "Changes to these terms", body: ["We will tell you before a change takes effect. You will be asked to agree to the new version before you publish your next event."] },
    { h: "Law and disputes", body: ["These terms are governed by the laws of India. If we disagree about something, we will first try to sort it out by talking. Otherwise, the courts in Jabalpur, Madhya Pradesh will decide."] },
    { h: "Contact", body: [contactLine] },
  ],
};
