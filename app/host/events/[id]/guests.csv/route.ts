import type { NextRequest } from "next/server";
import { currentUser } from "@/lib/auth";
import { longDate, time } from "@/lib/format";
import { guestList, hostEvent } from "@/lib/host";

/** The guest list as a spreadsheet file. Only the event's host gets it (the database checks this too). */
export async function GET(_req: NextRequest, { params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const me = await currentUser();
  if (!me?.host) return new Response("Not found", { status: 404 });
  const [ev, list] = await Promise.all([hostEvent(id), guestList(id)]);
  if (!ev || !list) return new Response("Not found", { status: 404 });
  const qs = list.questions.filter((q) => q.kind !== "agree");
  // a leading = + - @ would make a spreadsheet run the cell as a formula, so those get a quote in front
  const cell = (v: unknown) => {
    let s = String(v ?? "");
    if (/^[=+\-@\t\r]/.test(s)) s = `'${s}`;
    return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  const rows = [
    ["Date", "Time", "Name", "Phone", "Email", "Tickets", "People", "Entry code", "Been before", ...qs.map((q) => q.label), "Checked in"],
    ...list.guests.map((g) => [longDate(g.startsAt), time(g.startsAt), g.name, g.phone ?? "", g.email ?? "", g.items, g.qty, g.entryCode, g.beenBefore === null ? "" : g.beenBefore ? "Yes" : "First time",
      ...qs.map((q) => g.answers[q.id] ?? ""), g.checkedIn]),
  ];
  const csv = "﻿" + rows.map((r) => r.map(cell).join(",")).join("\r\n");
  const name = (ev.slug ?? "").replace(/[^a-z0-9-]/g, "") || "event";
  return new Response(csv, {
    headers: {
      "Content-Type": "text/csv; charset=utf-8",
      "Content-Disposition": `attachment; filename="${name}-guests.csv"`,
      "Cache-Control": "private, no-store",
    },
  });
}
