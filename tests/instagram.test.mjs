// instagramHandle turns what a host types into a clean username for the Instagram link on their events.
import test from "node:test";
import assert from "node:assert/strict";
import { instagramHandle, instagramUrl } from "../lib/instagram.ts";

test("usernames, @names and profile links all become the username", () => {
  for (const typed of ["mitti.studio", "@Mitti.Studio", " mitti.studio ", "instagram.com/mitti.studio", "https://www.instagram.com/mitti.studio/?hl=en", "http://m.instagram.com/mitti.studio"]) {
    assert.equal(instagramHandle(typed), "mitti.studio", typed);
  }
});

test("empty means no Instagram", () => {
  assert.equal(instagramHandle(""), "");
  assert.equal(instagramHandle("   "), "");
});

test("anything else is refused", () => {
  for (const bad of ["mitti studio", "mitti-studio", "a".repeat(31), "https://evil.com/mitti", "javascript:alert(1)", "@", "mitti/../x"]) {
    assert.equal(instagramHandle(bad), null, bad);
  }
});

test("the link opens the profile on instagram.com", () => {
  assert.equal(instagramUrl("mitti.studio"), "https://www.instagram.com/mitti.studio/");
});
