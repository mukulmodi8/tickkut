import { adminGet, when } from "@/lib/admin";
import { Empty } from "./ui";

type LogRow = { id: number; action: string; target: string; details: Record<string, unknown>; created_at: string; actor: string };

/** Short readable form of a log row's details (field names, from/to). Phone numbers are never in the log. */
function detail(d: Record<string, unknown>) {
  return Object.entries(d ?? {})
    .map(([k, v]) => `${k.replaceAll("_", " ")}: ${typeof v === "object" ? JSON.stringify(v) : String(v)}`)
    .join(" · ");
}

export default async function LogTab() {
  const log = await adminGet<LogRow[]>("admin_log_list", { p_limit: 300 });
  return (
    <>
      <p className="muted fine">Every change made on this page: who, when, what. Nobody can edit or delete this list.</p>
      {!log && <p className="form-err">Could not load the log.</p>}
      {log?.length === 0 && <Empty>No changes yet.</Empty>}
      <div className="adm-table-wrap">
        <table className="adm-table">
          <thead><tr><th>When</th><th>Who</th><th>What</th><th>Which</th><th>Details</th></tr></thead>
          <tbody>
            {(log ?? []).map((l) => (
              <tr key={l.id}>
                <td>{when(l.created_at)}</td><td>{l.actor}</td><td>{l.action.replaceAll("_", " ")}</td>
                <td className="adm-mono">{l.target.slice(0, 40)}</td><td className="fine">{detail(l.details)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </>
  );
}
