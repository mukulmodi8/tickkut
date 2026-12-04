import { contactLine } from "./shared";
import type { PolicyDoc } from "./types";

export const refunds: PolicyDoc = {
  slug: "refunds",
  title: "Cancellation and refund policy",
  short: "Cancellation policy",
  sections: [
    { h: "Paid tickets are final", body: ["Once you have booked and paid, a ticket cannot be cancelled or refunded. Please check the date, time, place and number of tickets before you pay.", "If you cannot come, ask the host before the event whether a friend can use your place. Please do not resell tickets."] },
    { h: "When you do get a full refund", body: ["You get everything you paid back, including the convenience fee, if:", { list: [
      "the host cancels the event, or it does not take place as listed;",
      "the host changes the date, time or place, and you tell us the new plan does not work for you;",
      "you were refused entry with a valid ticket, for a reason that was not your own behaviour or the age rule on the event page;",
      "you were charged twice, or money left your account but no ticket was made.",
    ] }] },
    { h: "Free events", body: ["A free booking can be cancelled any time before the event, from My bookings or your ticket link, so someone else can have your spot."] },
    { h: "Unfinished payments", body: ["If you started a booking but did not finish paying, nothing is charged. Your spots are released by themselves after a short while."] },
    { h: "Approval events", body: ["If a host approves your request for a paid event and you do not pay in time, the spot is released and nothing is charged."] },
    { h: "How refunds are paid", body: ["We send refunds back to the way you paid (UPI, card or bank). Banks usually show it within 5 to 7 working days.", "To ask about a refund, write to us with your booking ID."] },
    { h: "No-shows and late arrival", body: ["There is no refund if you do not turn up or arrive after the start."] },
    { h: "Contact", body: [contactLine] },
  ],
};
