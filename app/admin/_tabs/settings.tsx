import { supabaseServer } from "@/lib/supabase/server";
import { updateSettings } from "../actions";
import { Back, Sure } from "./ui";

// [column, label, unit, allowed range shown to the owner]. Amounts ending in _paise are shown and typed in rupees.
const FIELDS: [string, string, string, string][] = [
  ["fee_percent", "Convenience fee", "% of the ticket price", "0–30"],
  ["fee_cheap_percent", "Fee on very cheap tickets", "% of the price", "0–30"],
  ["fee_floor_paise", "Fee floor", "₹ per ticket", "0–500"],
  ["fee_lowest_paise", "Lowest fee ever", "₹ per ticket", "0–500"],
  ["fee_max_paise", "Fee maximum (up to the price below)", "₹ per ticket", "0–1000"],
  ["fee_above_from_paise", "Expensive tickets start at", "₹ ticket price", "0–1,00,000"],
  ["fee_above_percent", "Extra fee on expensive tickets", "% of the price above that", "0–30"],
  ["gateway_fee_percent", "Razorpay's cut added to the guest's fee (0 = Tickkut pays it)", "%", "0–10"],
  ["host_commission_percent", "Host commission (not used yet)", "%", "0–30"],
  ["payout_days_after_event", "Pay hosts after", "days", "0–30"],
  ["hold_minutes", "Seats held during checkout", "minutes", "5–60"],
  ["new_host_event_limit", "Unchecked hosts: upcoming events", "events", "0–50"],
  ["new_host_sales_limit_paise", "Unchecked hosts: paid sales limit", "₹", "0–10,00,000"],
  ["rating_days", "Guests can rate for", "days", "1–90"],
  ["rating_min_show", "Host score shows after", "ratings", "1–50"],
  ["host_list_days", "Hosts see the guest list for", "days after the date", "1–90"],
  ["personal_data_days", "Guest details deleted after", "days after the date", "30–730"],
  ["interest_keep_days", "“I'm interested” kept (no consent)", "days", "1–365"],
  ["approval_pay_hours", "Approved guests must pay within", "hours", "1–168"],
  ["enquiry_keep_days", "Enquiries kept for", "days", "30–730"],
];

export default async function SettingsTab() {
  const { data: s } = await (await supabaseServer()).from("app_settings").select("*").maybeSingle();
  if (!s) return <p className="form-err">Could not load the settings.</p>;
  const shown = (k: string) => (k.endsWith("_paise") ? String(Number(s[k]) / 100) : String(s[k] ?? ""));
  return (
    <>
      <div className="panel adm-warning">
        <b>Before you change a number:</b> these are what the site really charges and enforces. The policy pages (fees, cancellation,
        privacy) print the same numbers from the code file <code>lib/site.ts</code>, so a change here must be made there too, or the
        pages will say something different from what happens. Bookings already made keep the fee they were made with.
      </div>
      <form action={updateSettings} className="adm-form">
        <Back tab="settings" />
        <div className="adm-settings">
          {FIELDS.map(([k, label, unit, range]) => (
            <label key={k} className="field">
              <span>{label} <small>({unit}; {range})</small></span>
              <input name={`s_${k}`} defaultValue={shown(k)} inputMode="decimal" required />
            </label>
          ))}
        </div>
        <label className="field"><span>Emails come from <small>(e.g. Tickkut &lt;hello@tickkut.com&gt;; the domain must be set up in Resend)</small></span>
          <input name="s_email_from" defaultValue={String(s.email_from ?? "")} required />
        </label>
        <label className="field"><span>Site address in emails <small>(https://…, no path)</small></span>
          <input name="s_site_url" defaultValue={String(s.site_url ?? "")} required />
        </label>
        <div className="adm-row">
          <Sure label="I'm sure, and I'll update lib/site.ts to match" />
          <button className="btn small">Save settings</button>
        </div>
      </form>
    </>
  );
}
