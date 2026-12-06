# Tickkut SEO plan: Jabalpur first (2026-12-06)

Goal: when someone in Jabalpur searches "workshops in Jabalpur", "events in Jabalpur this weekend",
"pottery class Jabalpur" or "things to do in Jabalpur", a Tickkut page shows up.

## What we found

- The site is not online yet (tickkut.com is not deployed), so nothing is indexed. That is fine: we can launch with SEO built in.
- Today the pages say nothing about Jabalpur. Titles are generic ("Workshops", "Local events"), the city is kept in a
  cookie (Google never sees it), and there is no sitemap, no robots file and no event structured data.
- Searching "workshops in Jabalpur this weekend" and "events in Jabalpur tickets" (2026-12-06) shows mostly **old or
  past** listings: court and college PDFs, Luma pages, District's "upcoming events in Jabalpur" page, Insider and
  Bandsintown with "no upcoming events". **Fresh, well-organised Jabalpur pages have a real chance to rank.**
- District (district.in) has one city page, `/events/upcoming-events-in-jabalpur`. That is the pattern to beat with
  better, local pages.

## 1. Built into the site (code)

| # | Change | Why |
|---|---|---|
| 1 | City pages with the city in the address: `/jabalpur`, `/jabalpur/workshops`, `/jabalpur/events`, `/jabalpur/this-weekend`. The home page shows Jabalpur and links to them. | Google ranks pages, not cookies. Each city page is a page that can rank. Bhopal later gets `/bhopal/...` without changing anything. |
| 2 | Category pages **only when they have 3+ upcoming events**, e.g. `/jabalpur/workshops/pottery`, `/jabalpur/events/music`. Empty ones are `noindex`. | Thin, empty pages hurt the whole site. |
| 3 | Titles and descriptions that name the place: home "Workshops & Events in Jabalpur · Tickkut"; event "Clay Bowl Workshop in Napier Town, Jabalpur · Sat 7 Dec · Tickkut"; host "Asha Art Studio, Jabalpur: workshops & events". | The city name in the title is the strongest local signal a page has. |
| 4 | **Event structured data (JSON-LD `Event`)** on every public event page: name, start/end time (IST, `+05:30`), `eventStatus`, `eventAttendanceMode: Offline`, `location` (venue + area + Jabalpur, Madhya Pradesh, IN, PIN), `offers` (INR price, availability, booking URL), `organizer` (host), image. | Lets the event appear in Google's event results ("events near me", "this weekend"). The biggest single win. |
| 5 | Private events stay private: link-only and approval events get `noindex` and stay out of the sitemap. Hidden-address events give only the area in the data. | Protects hosts; matches the invite-only promise. |
| 6 | `Organization` + `WebSite` data on the home page (name, logo, tickkut.com, social profiles once they exist). | Helps Google understand the brand "Tickkut". |
| 7 | `app/sitemap.ts` (public events, city and category pages, host pages, policy pages) and `app/robots.ts` blocking `/host`, `/account`, `/bookings`, `/checkout`, `/signin`, `/auth`. | So Google finds every public page and skips private ones. |
| 8 | `lang="en-IN"`, canonical addresses on every page, ended events keep their page (with "This event has ended" and links to upcoming ones) instead of a 404. | Correct region, no duplicates, no broken links from shares. |
| 9 | Event share image with the title, date and "Jabalpur" (Open Graph). | Better previews in WhatsApp and Instagram, where most sharing happens. |
| 10 | A short, real paragraph on each city page about Jabalpur (areas such as Napier Town, Civil Lines, Wright Town, Vijay Nagar; what kinds of events run here), written by us, not generated filler. | Gives the page local substance beyond a list. |

**Not now:** Hindi pages (add `/hi/...` with hreflang later, if people search in Hindi), and area pages
like `/jabalpur/napier-town` (only once each area has regular events; never more than a handful).

## 2. Off the site (the user does these after launch)

1. **Google Search Console** and **Bing Webmaster Tools**: add tickkut.com, submit `tickkut.com/sitemap.xml`.
2. **Google Business Profile: probably not for Tickkut itself.** Google only allows profiles for businesses that meet
   customers in person at an address or in an area. An online booking site with no office does not qualify. If you
   later have a staffed office in Jabalpur, it can have one. **Hosts with a studio or venue should have their own profile**
   and link to their Tickkut page, which also brings visitors to Tickkut.
3. **Instagram and WhatsApp**: put tickkut.com in the bio, and hosts share their `tickkut.com/h/...` links. These links
   bring both visitors and Google's trust.
4. **Local mentions**: Jabalpur news sites and Instagram pages ("Jabalpur events", college clubs, cafes) linking to a
   Tickkut event or city page. One real local link is worth more than many directory listings.
5. **Ask guests to rate hosts**: ratings show on event pages and make them more useful.

## 3. How we will know it works

- **Leading sign (2–4 weeks after launch):** Search Console shows city and event pages as "Indexed" and the first
  impressions for searches containing "Jabalpur".
- **Win:** a Tickkut page on page 1 for "workshops in Jabalpur" or "events in Jabalpur this weekend" within about
  3 months, and event results showing Tickkut events.
- **If it fails:** if pages are not indexed after 4 weeks, check Search Console's "Pages" report first (blocked, noindex,
  or "crawled, not indexed" means the pages look too thin: add more events and the city text).
