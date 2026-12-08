/** Turns what a host types ("@mitti.studio", "mitti.studio", "instagram.com/mitti.studio", a full profile link) into a
 *  username: "" when left empty, null when it is not a valid Instagram username (letters, digits, dots, underscores, up to 30). */
export function instagramHandle(raw: string): string | null {
  let s = raw.trim();
  if (!s) return "";
  const link = s.match(/^(?:https?:\/\/)?(?:www\.|m\.)?instagram\.com\/([^/?#\s]+)/i);
  if (link) s = link[1]!;
  s = s.replace(/^@/, "").toLowerCase();
  return /^[a-z0-9._]{1,30}$/.test(s) ? s : null;
}

export const instagramUrl = (handle: string) => `https://www.instagram.com/${encodeURIComponent(handle)}/`;
