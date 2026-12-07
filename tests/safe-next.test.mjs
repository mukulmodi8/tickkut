// safeNext decides where people land after signing in. It must never send them to another website.
import test from "node:test";
import assert from "node:assert/strict";
import { safeNext } from "../lib/safe-next.ts";

test("pages on this site are allowed", () => {
  assert.equal(safeNext("/bookings"), "/bookings");
  assert.equal(safeNext("/events/clay?x=1"), "/events/clay?x=1");
});

test("other websites and tricks fall back to /", () => {
  for (const bad of ["//evil.com", "/\\evil.com", "/\t/evil.com", "/\n/evil.com", "https://evil.com", "evil.com", "", undefined]) {
    assert.equal(safeNext(bad), "/", `let through: ${JSON.stringify(bad)}`);
  }
  assert.equal(safeNext("//evil.com", "/host"), "/host");
});
