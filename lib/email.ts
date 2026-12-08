// Resend email helper, server side only. Uses RESEND_API_KEY from .env.local / Vercel (never NEXT_PUBLIC_).
import "server-only"; // build error if a browser component ever imports this
import { SITE } from "@/lib/site";

export interface EnquiryEmail {
  city: string;
  name: string;
  phone: string;
  email: string;
  what: string;
  message: string;
}

function escapeHtml(s: string) {
  return s.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;", "'": "&#39;" }[c]!));
}

function oneLine(s: string) {
  return s.replace(/[\r\n]+/g, " ").trim();
}

export function buildEnquiryEmail(e: EnquiryEmail) {
  const to = process.env.ENQUIRY_NOTIFY_EMAIL?.trim() || SITE.contactEmail;
  const from = process.env.RESEND_FROM?.trim() || `${SITE.name} <${SITE.contactEmail}>`;
  const subject = `[Tickkut Enquiry] ${oneLine(e.city)} - ${oneLine(e.name)}`;
  const rows: [string, string][] = [
    ["City", e.city],
    ["Name", e.name],
    ["Hosts", e.what],
    ["Phone", e.phone || "—"],
    ["Email", e.email || "—"],
    ["Message", e.message || "—"],
  ];
  const text = ["New city enquiry on Tickkut:", "", ...rows.map(([k, v]) => `${k}: ${v}`)].join("\n");
  const html = [
    "<p><strong>New city enquiry on Tickkut</strong></p>",
    '<table cellpadding="6" cellspacing="0" border="0" style="border-collapse:collapse;font-family:sans-serif;font-size:14px">',
    ...rows.map(([k, v]) => `<tr><th align="left" valign="top" style="color:#555">${escapeHtml(k)}</th><td>${escapeHtml(v).replace(/\n/g, "<br>")}</td></tr>`),
    "</table>",
  ].join("");
  const replyTo = e.email ? oneLine(e.email) : undefined;
  return { from, to, subject, text, html, ...(replyTo ? { reply_to: replyTo } : {}) };
}

/** Sends a city enquiry notification via Resend. No-op if RESEND_API_KEY or recipient is missing. */
export async function sendEnquiryNotification(e: EnquiryEmail): Promise<boolean> {
  const key = process.env.RESEND_API_KEY?.trim();
  if (!key) return false;
  const payload = buildEnquiryEmail(e);
  if (!payload.to || !payload.from) return false;
  const res = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${key}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(payload),
    cache: "no-store",
  });
  if (!res.ok) throw new Error(`Resend failed (${res.status}): ${(await res.text()).slice(0, 300)}`);
  return true;
}
