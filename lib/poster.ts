import { SUPABASE_URL } from "@/lib/supabase/env";

/** Public address of an uploaded poster (events.poster_path, a path in the "posters" Storage bucket). */
export const posterPublicUrl = (path: string) => (path ? `${SUPABASE_URL}/storage/v1/object/public/posters/${path}` : "");
