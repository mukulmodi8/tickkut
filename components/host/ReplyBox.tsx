"use client";
import { startTransition, useActionState, useState } from "react";
import { replyRating } from "@/lib/actions/host";

/** The host's one public reply under a guest's rating: write, change or remove it. */
export default function ReplyBox({ rating, reply }: { rating: string; reply: string | null }) {
  const [state, action, pending] = useActionState(replyRating, {});
  const [open, setOpen] = useState(false);
  if (!open) {
    return <button type="button" className="linkish" onClick={() => setOpen(true)}>{reply ? "Change your reply" : "Reply publicly"}</button>;
  }
  return (
    <form className="hr-reply" action={action}
      onSubmit={(e) => { e.preventDefault(); const data = new FormData(e.currentTarget); startTransition(() => action(data)); }}>
      <input type="hidden" name="rating" value={rating} />
      <label className="field"><span>Your reply <small>(shown under the review on your page; leave empty to remove it)</small></span>
        <textarea name="reply" rows={3} maxLength={500} defaultValue={reply ?? ""} placeholder="Thank you for coming!" /></label>
      {state.error && <p className="form-err" role="alert">{state.error}</p>}
      {state.saved && !pending && <p className="ed-ok" role="status">Saved.</p>}
      <div className="rate-acts">
        <button className="btn small" disabled={pending}>{pending ? "Saving…" : "Save reply"}</button>
        <button type="button" className="btn small ghost" onClick={() => setOpen(false)}>Close</button>
      </div>
    </form>
  );
}
