import Link from "next/link";

const IDEAS = [
  ["🎨", "Art & Craft", "Pottery, painting, calligraphy"], ["🍳", "Food & Cooking", "Baking, regional dishes, tastings"],
  ["🧭", "Heritage Walks", "Madan Mahal, old-city stories"], ["🧘", "Wellness", "Yoga, breathwork, morning runs"],
  ["🎵", "Music & Open Mic", "Jam nights, poetry, stand-up"], ["🤝", "Meetups", "Book clubs, founders, hobbies"],
  ["📷", "Photography", "Photo walks at Bhedaghat"], ["🎲", "Board Games", "Game nights over chai"],
] as const;

/** "What can you host?" under the events: ideas, three steps, and the way in. */
export default function HostIdeas() {
  return (
    <section className="wrap section host-ideas" aria-labelledby="ideas-h">
      <div className="sec-head"><h2 id="ideas-h">What can you host?</h2><span className="muted">Teach a skill, start a club, show people your city</span></div>
      <div className="cat-tiles">
        {IDEAS.map(([icon, name, line]) => (
          <Link key={name} className="cat-tile" href={`/for-hosts?cat=${encodeURIComponent(name)}`}>
            <span className="ci" aria-hidden="true">{icon}</span><b>{name}</b><small>{line}</small>
          </Link>
        ))}
      </div>
      <p className="muted ideas-note">Tap one to start an event in that category.</p>
      <div className="steps">
        <div className="step"><span className="n">1</span><b>Sign up with your phone</b><small>No forms to post, no app to install.</small></div>
        <div className="step"><span className="n">2</span><b>Add your event in 2 minutes</b><small>Date, venue, price and your poster. It goes live straight away.</small></div>
        <div className="step"><span className="n">3</span><b>Get paid after the event</b><small>Guests pay online. Your share goes to your bank.</small></div>
      </div>
      <div className="host-ideas-cta"><Link className="btn" href="/for-hosts">Start hosting, it&apos;s free</Link><span className="muted">Free to list. No sign-up or monthly charges.</span></div>
    </section>
  );
}
