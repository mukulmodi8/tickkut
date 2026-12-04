import { cookies } from "next/headers";
import { CITY_COOKIE, SITE, isLiveCity } from "./site";

/** The visitor's chosen city (cookie) if it is live, otherwise the default launch city. */
export async function currentCity() {
  const c = (await cookies()).get(CITY_COOKIE)?.value;
  const v = c ? decodeURIComponent(c) : "";
  return isLiveCity(v) ? v : SITE.defaultCity;
}
