"use client";
import { usePathname, useRouter } from "next/navigation";
import { useEffect, useRef } from "react";

const LISTS = ["/", "/workshops", "/local-events"];

/** "Search workshops, events, hosts". On a list page it filters as you type (the words go into ?q= without reloading);
 *  anywhere else, pressing Enter opens Explore with the search filled in. */
export default function SearchBox() {
  const path = usePathname();
  const router = useRouter();
  const input = useRef<HTMLInputElement>(null);
  const onList = LISTS.includes(path);

  // keep the box in step with the address (back button, a fresh page)
  useEffect(() => {
    if (input.current) input.current.value = onList ? new URLSearchParams(location.search).get("q") ?? "" : "";
  }, [path, onList]);

  function setQuery(q: string) {
    const url = q.trim() ? `${path}?q=${encodeURIComponent(q)}` : path;
    window.history.replaceState(null, "", url);
  }

  return (
    <form className="search" role="search" action="/" onSubmit={(e) => {
      e.preventDefault();
      const q = input.current?.value.trim() ?? "";
      if (onList) setQuery(q); else router.push(q ? `/?q=${encodeURIComponent(q)}` : "/");
      input.current?.blur();
    }}>
      <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden="true"><circle cx="11" cy="11" r="7" /><path d="M20 20l-3.5-3.5" /></svg>
      <input ref={input} name="q" type="search" placeholder="Search workshops, events, hosts" aria-label="Search workshops, events and hosts"
        autoComplete="off" enterKeyHint="search" onChange={(e) => { if (onList) setQuery(e.target.value); }} />
    </form>
  );
}
