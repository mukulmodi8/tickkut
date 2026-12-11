// The event page shows the fee from lib/site.ts feePaise(); the database charges fee_for_price(). Same worked examples as
// tests/sql/9e-fee-rules-check.sql, so the page never shows a different fee than checkout.
import test from "node:test";
import assert from "node:assert/strict";
import { feePaise } from "../lib/site.ts";

test("feePaise matches the database fee rule", () => {
  for (const [price, fee] of [[0, 0], [4900, 1000], [6600, 1000], [7900, 1200], [9900, 1200], [11900, 1200], [12000, 1200], [14000, 1400],
    [14900, 1500], [19900, 2000], [29900, 3000], [35000, 3500], [48000, 4800], [49900, 5000], [79900, 8000], [84900, 8500], [98900, 9900],
    [99000, 9900], [100000, 9900], [100100, 9900], [101600, 9900], [101700, 10000], [119900, 10500], [150000, 11400], [200000, 12900],
    [300000, 15900], [500000, 21900], [1000000, 36900]]) assert.equal(feePaise(price), fee, `fee for ${price} paise`);
});
