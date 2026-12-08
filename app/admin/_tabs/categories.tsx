import { adminGet } from "@/lib/admin";
import { supabaseServer } from "@/lib/supabase/server";
import { deleteCategory, saveCategory } from "../actions";
import { Back, Sure } from "./ui";

type Category = { name: string; kind: "workshop" | "event"; icon: string; sort: number; hidden: boolean; events: number };

function Fields({ c }: { c?: Category }) {
  return (
    <>
      <label className="field adm-icon"><span>Icon</span><input name="icon" defaultValue={c?.icon ?? ""} maxLength={8} /></label>
      <label className="field adm-grow"><span>Name</span><input name="name" defaultValue={c?.name ?? ""} required minLength={2} maxLength={40} /></label>
      <label className="field"><span>Type</span>
        <select name="kind" defaultValue={c?.kind ?? "workshop"}><option value="workshop">Workshop</option><option value="event">Event</option></select>
      </label>
      <label className="field adm-num"><span>Order</span><input name="sort" type="number" min={0} max={9999} defaultValue={c?.sort ?? 99} /></label>
      <label className="adm-sure"><input type="checkbox" name="hidden" defaultChecked={c?.hidden} /> Hidden</label>
    </>
  );
}

export default async function CategoriesTab() {
  const [cats, { data: cities }] = await Promise.all([
    adminGet<Category[]>("admin_categories"),
    (await supabaseServer()).from("cities").select("name, state, live, sort").order("sort"),
  ]);
  return (
    <>
      <h2>Categories</h2>
      <p className="muted fine">
        Hosts pick these in the event form. Renaming one renames it on its events too. Hidden ones disappear from the form;
        events already in them stay. A category can be deleted only if no event ever used it.
      </p>
      {!cats && <p className="form-err">Could not load the categories.</p>}
      <ul className="adm-list">
        {(cats ?? []).map((c) => (
          <li key={c.name} className={`panel adm-cat${c.hidden ? " adm-done" : ""}`}>
            <form action={saveCategory} className="adm-row">
              <Back tab="categories" />
              <input type="hidden" name="old" value={c.name} />
              <Fields c={c} />
              <span className="muted fine">{c.events} events</span>
              <button className="btn small">Save</button>
            </form>
            {c.events === 0 && (
              <form action={deleteCategory} className="adm-inline">
                <Back tab="categories" />
                <input type="hidden" name="name" value={c.name} />
                <Sure />
                <button className="btn small ghost">Delete</button>
              </form>
            )}
          </li>
        ))}
      </ul>
      <h2>Add a category</h2>
      <form action={saveCategory} className="panel adm-row">
        <Back tab="categories" />
        <Fields />
        <button className="btn small">Add</button>
      </form>

      <h2>Cities</h2>
      <p className="muted fine">
        Read only. Which cities are live is set in the site's code (<code>lib/site.ts</code>, liveCities), so ask your developer
        (or Claude) to switch a city on.
      </p>
      <ul className="adm-log">
        {(cities ?? []).map((c) => <li key={c.name}><b>{c.name}</b> <span className="muted">{c.state}{c.live ? " · live" : ""}</span></li>)}
      </ul>
    </>
  );
}
