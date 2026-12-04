import HomePage from "@/components/home/HomePage";

export const metadata = { title: "Local events" };
export default function Page() {
  return <HomePage kind="event" />;
}
