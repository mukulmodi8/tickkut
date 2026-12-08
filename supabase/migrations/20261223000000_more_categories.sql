-- More categories for the event form (decided 2026-12-08). The form reads this table, so they show up straight away.
-- Safe to run twice (on conflict do nothing).
insert into public.categories (name, kind, icon, sort) values
  ('Dance', 'workshop', '💃', 11), ('Music Classes', 'workshop', '🎸', 12), ('Writing & Poetry', 'workshop', '✍️', 13),
  ('Tech & Digital', 'workshop', '💻', 14), ('Business & Money', 'workshop', '📈', 15), ('Languages', 'workshop', '🗣️', 16),
  ('Kids & Teens', 'workshop', '🧒', 17), ('Gardening & Eco', 'workshop', '🌱', 18),
  ('Comedy', 'event', '😂', 19), ('Sports & Fitness', 'event', '🏃', 20), ('Outdoors & Trips', 'event', '🏕️', 21),
  ('Film & Screenings', 'event', '🎬', 22), ('Culture & Festivals', 'event', '🙏', 23), ('Book Club', 'event', '📚', 24),
  ('Parties & Nightlife', 'event', '🎉', 25), ('Volunteering', 'event', '❤️', 26)
on conflict (name) do nothing;
