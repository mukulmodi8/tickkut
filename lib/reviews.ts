// Guest ratings: a host's public reviews (host_reviews) and the host's own list with replies (host_ratings).
import { supabaseConfigured } from "@/lib/data";
import { supabaseServer } from "@/lib/supabase/server";

export interface Review {
  id: string; name: string; stars: number; tags: string[]; review: string; hostReply: string | null; createdAt: string; eventTitle: string;
}

/* eslint-disable @typescript-eslint/no-explicit-any */
const toReview = (r: any): Review => ({
  id: r.id, name: r.display_name, stars: r.stars, tags: r.tags ?? [], review: r.review ?? "", hostReply: r.host_reply ?? null,
  createdAt: r.created_at, eventTitle: r.event_title,
});

/** A host's visible ratings, newest first (only approved hosts; hidden ones never come back). */
export async function hostReviews(slug: string): Promise<Review[]> {
  if (!supabaseConfigured()) return [];
  const { data, error } = await (await supabaseServer()).rpc("host_reviews", { p_slug: slug });
  return error || !Array.isArray(data) ? [] : data.map(toReview);
}

export interface HostRating extends Review { hidden: boolean; reported: boolean; startsAt: string }

/** The signed-in host's ratings with their score (the score counts only visible ratings). */
export async function hostRatings(): Promise<{ avg: number | null; count: number; minShow: number; ratings: HostRating[] }> {
  const { data, error } = await (await supabaseServer()).rpc("host_ratings");
  const d = data as any;
  if (error || !d) return { avg: null, count: 0, minShow: 3, ratings: [] };
  return {
    avg: d.avg == null ? null : Number(d.avg), count: d.count ?? 0, minShow: d.min_show ?? 3,
    ratings: (d.ratings ?? []).map((r: any) => ({ ...toReview(r), hidden: r.hidden, reported: r.reported, startsAt: r.starts_at })),
  };
}
/* eslint-enable @typescript-eslint/no-explicit-any */
