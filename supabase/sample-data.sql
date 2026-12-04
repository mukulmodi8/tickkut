-- SAMPLE DATA for trying Tickkut. Made by scripts/seed/make-sql.mjs from scripts/seed/seed.json.
-- Paste into Supabase > SQL editor > Run, AFTER the migration. Remove it before launch with remove-sample-data.sql.
-- Safe to run again: it first removes the sample rows from an earlier run.
begin;
delete from public.bookings where event_id in (select e.id from public.events e join public.hosts h on h.id = e.host_id where h.profile_id in (select id from auth.users where email like '%@sample.tickkut.invalid'));
delete from public.events where host_id in (select id from public.hosts where profile_id in (select id from auth.users where email like '%@sample.tickkut.invalid'));
delete from public.hosts where profile_id in (select id from auth.users where email like '%@sample.tickkut.invalid');
delete from auth.users where email like '%@sample.tickkut.invalid';
insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values ('00000000-0000-0000-0000-000000000000', md5('tickkut-sample-user-mitti-studio')::uuid, 'authenticated', 'authenticated', 'mitti-studio@sample.tickkut.invalid', jsonb_build_object('full_name', 'Mitti Studio'), now(), now());
insert into public.hosts (id, profile_id, slug, public_name, about, city, status, verified_at, avatar_colors)
  values (md5('tickkut-sample-host-mitti-studio')::uuid, md5('tickkut-sample-user-mitti-studio')::uuid, 'mitti-studio', 'Mitti Studio', 'A small pottery and clay studio in Napier Town. We teach wheel-throwing and hand-building to complete beginners.', 'Jabalpur', 'approved', now(), array['#e11d48', '#f97316']::text[]);
insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values ('00000000-0000-0000-0000-000000000000', md5('tickkut-sample-user-chai-and-verse')::uuid, 'authenticated', 'authenticated', 'chai-and-verse@sample.tickkut.invalid', jsonb_build_object('full_name', 'Chai & Verse'), now(), now());
insert into public.hosts (id, profile_id, slug, public_name, about, city, status, verified_at, avatar_colors)
  values (md5('tickkut-sample-host-chai-and-verse')::uuid, md5('tickkut-sample-user-chai-and-verse')::uuid, 'chai-and-verse', 'Chai & Verse', 'Spoken word evenings in Hindi, Urdu and English, with chai on the house.', 'Jabalpur', 'approved', now(), array['#7c3aed', '#e11d48']::text[]);
insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values ('00000000-0000-0000-0000-000000000000', md5('tickkut-sample-user-narmada-walks')::uuid, 'authenticated', 'authenticated', 'narmada-walks@sample.tickkut.invalid', jsonb_build_object('full_name', 'Narmada Heritage Walks'), now(), now());
insert into public.hosts (id, profile_id, slug, public_name, about, city, status, verified_at, avatar_colors)
  values (md5('tickkut-sample-host-narmada-walks')::uuid, md5('tickkut-sample-user-narmada-walks')::uuid, 'narmada-walks', 'Narmada Heritage Walks', 'Morning walks through old Jabalpur: forts, ghats, markets and the stories behind them.', 'Jabalpur', 'approved', now(), array['#0f766e', '#ca8a04']::text[]);
insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values ('00000000-0000-0000-0000-000000000000', md5('tickkut-sample-user-dice-den')::uuid, 'authenticated', 'authenticated', 'dice-den@sample.tickkut.invalid', jsonb_build_object('full_name', 'Dice Den'), now(), now());
insert into public.hosts (id, profile_id, slug, public_name, about, city, status, verified_at, avatar_colors)
  values (md5('tickkut-sample-host-dice-den')::uuid, md5('tickkut-sample-user-dice-den')::uuid, 'dice-den', 'Dice Den', 'Board game nights for new and seasoned players. We bring 80+ games and teach every one.', 'Jabalpur', 'pending', null, array['#1d4ed8', '#ffc21a']::text[]);
insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values ('00000000-0000-0000-0000-000000000000', md5('tickkut-sample-user-lens-club')::uuid, 'authenticated', 'authenticated', 'lens-club@sample.tickkut.invalid', jsonb_build_object('full_name', 'Lens Club Jabalpur'), now(), now());
insert into public.hosts (id, profile_id, slug, public_name, about, city, status, verified_at, avatar_colors)
  values (md5('tickkut-sample-host-lens-club')::uuid, md5('tickkut-sample-user-lens-club')::uuid, 'lens-club', 'Lens Club Jabalpur', 'Photo walks and phone photography classes led by working photographers.', 'Jabalpur', 'approved', now(), array['#be123c', '#3b0a14']::text[]);
insert into public.events (id, code, slug, host_id, title, tagline, about, kind, category, city, area, venue_name, venue_is_private, colors,
    duration_min, language, age_limit, learn, included, status, privacy, max_per_booking, guest_questions, announce_text)
  values (md5('tickkut-sample-ev-ev-pottery')::uuid, 'k7m2qp9a', 'wheel-pottery-for-beginners', md5('tickkut-sample-host-mitti-studio')::uuid, 'Wheel Pottery for Beginners', 'Get your hands muddy, take home a bowl.', 'Sit at the wheel for the first time. We show you how to centre the clay, open it and pull up walls, then you make two pieces of your own. We glaze and fire your best one and you collect it a week later.', 'workshop', 'Art & Craft', 'Jabalpur',
    'Napier Town', 'Mitti Studio, Napier Town', false, array['#9f1239', '#f97316', '#ffd84d']::text[], 150, 'Hindi / English', '12+', array['Centring clay on the wheel', 'Opening and pulling walls', 'Trimming and finishing', 'Glaze colours']::text[], array['All clay and tools', 'One fired piece to keep', 'Apron', 'Chai and biscuits']::text[],
    'published', 'public', 4, '[{"id":"q1","label":"Have you worked on a pottery wheel before?","kind":"yes_no","required":true}]'::jsonb, null);
insert into public.tiers (event_id, name, price_paise, note, sort) values (md5('tickkut-sample-ev-ev-pottery')::uuid, 'Single seat', 149900, 'One wheel, one person', 0);
insert into public.tiers (event_id, name, price_paise, note, sort) values (md5('tickkut-sample-ev-ev-pottery')::uuid, 'Pair at one wheel', 249900, 'Two people share a wheel', 1);
insert into public.sessions (event_id, starts_at, capacity)
  values (md5('tickkut-sample-ev-ev-pottery')::uuid, (((now() at time zone 'Asia/Kolkata')::date + 2) + time '11:00') at time zone 'Asia/Kolkata', 12);
insert into public.sessions (event_id, starts_at, capacity)
  values (md5('tickkut-sample-ev-ev-pottery')::uuid, (((now() at time zone 'Asia/Kolkata')::date + 2) + time '16:00') at time zone 'Asia/Kolkata', 12);
insert into public.sessions (event_id, starts_at, capacity)
  values (md5('tickkut-sample-ev-ev-pottery')::uuid, (((now() at time zone 'Asia/Kolkata')::date + 9) + time '11:00') at time zone 'Asia/Kolkata', 12);
insert into public.events (id, code, slug, host_id, title, tagline, about, kind, category, city, area, venue_name, venue_is_private, colors,
    duration_min, language, age_limit, learn, included, status, privacy, max_per_booking, guest_questions, announce_text)
  values (md5('tickkut-sample-ev-ev-poetry')::uuid, 'p4x8vt2c', 'poetry-and-chai-slam', md5('tickkut-sample-host-chai-and-verse')::uuid, 'Poetry & Chai Slam', 'Words, warm chai, open hearts.', 'An evening of spoken word in three languages. Listen, or put your name down to read your own piece. Chai on the house.', 'event', 'Music & Open Mic', 'Jabalpur',
    'Wright Town', 'The Courtyard Cafe, Wright Town', false, array['#4c1d95', '#e11d48', '#ffc21a']::text[], 120, 'Hindi / Urdu / English', '14+', array['Featured poets', 'Open slam round', 'Three languages', 'Chai included']::text[], array['A cup of chai', 'Open seating', 'Poetry zine for performers']::text[],
    'published', 'public', 6, '[]'::jsonb, null);
insert into public.tiers (event_id, name, price_paise, note, sort) values (md5('tickkut-sample-ev-ev-poetry')::uuid, 'Listener', 19900, 'Entry with a cup of chai', 0);
insert into public.tiers (event_id, name, price_paise, note, sort) values (md5('tickkut-sample-ev-ev-poetry')::uuid, 'Perform', 9900, 'Sign up to read a piece', 1);
insert into public.sessions (event_id, starts_at, capacity)
  values (md5('tickkut-sample-ev-ev-poetry')::uuid, (((now() at time zone 'Asia/Kolkata')::date + 0) + time '18:30') at time zone 'Asia/Kolkata', 70);
insert into public.sessions (event_id, starts_at, capacity)
  values (md5('tickkut-sample-ev-ev-poetry')::uuid, (((now() at time zone 'Asia/Kolkata')::date + 7) + time '18:30') at time zone 'Asia/Kolkata', 70);
insert into public.events (id, code, slug, host_id, title, tagline, about, kind, category, city, area, venue_name, venue_is_private, colors,
    duration_min, language, age_limit, learn, included, status, privacy, max_per_booking, guest_questions, announce_text)
  values (md5('tickkut-sample-ev-ev-fort')::uuid, 'h2w9rm5d', 'madan-mahal-fort-sunrise-walk', md5('tickkut-sample-host-narmada-walks')::uuid, 'Madan Mahal Fort Sunrise Walk', 'Climb to a 1,000-year-old fort before the city wakes.', 'A slow climb to Madan Mahal fort at first light, with stories of the Gond kings, the balancing rock on the way down, and poha at a 60-year-old stall to finish.', 'event', 'Heritage Walks', 'Jabalpur',
    'Madan Mahal', 'Meet at Madan Mahal hill gate', false, array['#134e4a', '#ca8a04', '#fde68a']::text[], 180, 'Hindi', '10+', array['Gond history', 'Balancing Rock', 'Old city lanes', 'Breakfast stop']::text[], array['Guide', 'Water', 'Poha and chai']::text[],
    'published', 'public', 6, '[]'::jsonb, null);
insert into public.tiers (event_id, name, price_paise, note, sort) values (md5('tickkut-sample-ev-ev-fort')::uuid, 'Walker', 34900, null, 0);
insert into public.sessions (event_id, starts_at, capacity)
  values (md5('tickkut-sample-ev-ev-fort')::uuid, (((now() at time zone 'Asia/Kolkata')::date + 1) + time '05:45') at time zone 'Asia/Kolkata', 25);
insert into public.sessions (event_id, starts_at, capacity)
  values (md5('tickkut-sample-ev-ev-fort')::uuid, (((now() at time zone 'Asia/Kolkata')::date + 8) + time '05:45') at time zone 'Asia/Kolkata', 25);
insert into public.events (id, code, slug, host_id, title, tagline, about, kind, category, city, area, venue_name, venue_is_private, colors,
    duration_min, language, age_limit, learn, included, status, privacy, max_per_booking, guest_questions, announce_text)
  values (md5('tickkut-sample-ev-ev-games')::uuid, 'g5n3ks8b', 'board-game-night', md5('tickkut-sample-host-dice-den')::uuid, 'Board Game Night', '80+ games, we teach every one.', 'Come alone or bring friends. We seat you at a table, teach a game in five minutes and swap tables through the night.', 'event', 'Board Games', 'Jabalpur',
    'Vijay Nagar', 'Dice Den, Vijay Nagar', false, array['#1e3a8a', '#2563eb', '#ffc21a']::text[], 210, 'Hindi / English', '13+', array['Party games', 'Strategy games', 'Meet new people', 'Prizes for winners']::text[], array['Entry', 'Game guide at every table', 'One drink']::text[],
    'published', 'public', 8, '[]'::jsonb, null);
insert into public.tiers (event_id, name, price_paise, note, sort) values (md5('tickkut-sample-ev-ev-games')::uuid, 'Entry', 29900, null, 0);
insert into public.sessions (event_id, starts_at, capacity)
  values (md5('tickkut-sample-ev-ev-games')::uuid, (((now() at time zone 'Asia/Kolkata')::date + 3) + time '19:00') at time zone 'Asia/Kolkata', 40);
insert into public.sessions (event_id, starts_at, capacity)
  values (md5('tickkut-sample-ev-ev-games')::uuid, (((now() at time zone 'Asia/Kolkata')::date + 10) + time '19:00') at time zone 'Asia/Kolkata', 40);
insert into public.events (id, code, slug, host_id, title, tagline, about, kind, category, city, area, venue_name, venue_is_private, colors,
    duration_min, language, age_limit, learn, included, status, privacy, max_per_booking, guest_questions, announce_text)
  values (md5('tickkut-sample-ev-ev-phone')::uuid, 'f8c2ld6e', 'phone-photography-masterclass', md5('tickkut-sample-host-lens-club')::uuid, 'Phone Photography Masterclass', 'Better photos with the phone in your pocket.', 'Light, framing and editing for phone cameras, then a short walk around Sadar to practise. Bring a charged phone.', 'workshop', 'Photography', 'Jabalpur',
    'Sadar', 'Lens Club studio, Sadar', false, array['#3b0a14', '#be123c', '#fb7185']::text[], 180, 'Hindi / English', 'All ages', array['Light and framing', 'Portrait mode done right', 'Night shots', 'Editing in free apps']::text[], array['Class and walk', 'Preset pack', 'Certificate']::text[],
    'published', 'public', 4, '[]'::jsonb, null);
insert into public.tiers (event_id, name, price_paise, note, sort) values (md5('tickkut-sample-ev-ev-phone')::uuid, 'Standard', 79900, null, 0);
insert into public.tiers (event_id, name, price_paise, note, sort) values (md5('tickkut-sample-ev-ev-phone')::uuid, 'With 1:1 review', 119900, '15-minute review of your photos', 1);
insert into public.sessions (event_id, starts_at, capacity)
  values (md5('tickkut-sample-ev-ev-phone')::uuid, (((now() at time zone 'Asia/Kolkata')::date + 5) + time '15:00') at time zone 'Asia/Kolkata', 20);
insert into public.events (id, code, slug, host_id, title, tagline, about, kind, category, city, area, venue_name, venue_is_private, colors,
    duration_min, language, age_limit, learn, included, status, privacy, max_per_booking, guest_questions, announce_text)
  values (md5('tickkut-sample-ev-ev-resume')::uuid, 'r3t7yb4f', 'resume-and-interview-clinic', md5('tickkut-sample-host-lens-club')::uuid, 'Free Resume Clinic', 'Bring your CV, leave with a better one.', 'Volunteers from local companies review your resume line by line and run a short mock interview.', 'workshop', 'Career', 'Jabalpur',
    'Wright Town', 'Community hall, Wright Town', false, array['#78350f', '#d97706', '#fef3c7']::text[], 90, 'English', '16+', array['Resume structure', 'Writing results, not duties', 'Mock interview']::text[], array['Printed feedback sheet']::text[],
    'published', 'public', 1, '[]'::jsonb, null);
insert into public.tiers (event_id, name, price_paise, note, sort) values (md5('tickkut-sample-ev-ev-resume')::uuid, 'Free seat', 0, null, 0);
insert into public.sessions (event_id, starts_at, capacity)
  values (md5('tickkut-sample-ev-ev-resume')::uuid, (((now() at time zone 'Asia/Kolkata')::date + 4) + time '10:30') at time zone 'Asia/Kolkata', 30);
insert into public.events (id, code, slug, host_id, title, tagline, about, kind, category, city, area, venue_name, venue_is_private, colors,
    duration_min, language, age_limit, learn, included, status, privacy, max_per_booking, guest_questions, announce_text)
  values (md5('tickkut-sample-ev-ev-house')::uuid, 'x9q4mz7h', 'rooftop-house-party', md5('tickkut-sample-host-chai-and-verse')::uuid, 'Rooftop Music House Party', 'Invite-only acoustic night on a rooftop.', 'A small acoustic night for friends of the community. Share the link only with people you would invite to your own home. The full address is on your ticket.', 'event', 'House Party', 'Jabalpur',
    'Gorakhpur', 'A private rooftop in Gorakhpur', true, array['#831843', '#db2777', '#ffd84d']::text[], 180, 'Hindi / English', '18+', array['Two acoustic sets', 'Rooftop view', 'Snacks']::text[], array['Entry', 'Snacks']::text[],
    'published', 'link_only', 2, '[{"id":"q1","label":"Your Instagram ID","kind":"text","required":false},{"id":"q2","label":"Your age","kind":"number","required":true},{"id":"q3","label":"Veg or non-veg?","kind":"choice","required":true,"choices":["Veg","Non-veg"]}]'::jsonb, null);
insert into public.event_secrets (event_id, full_address) values (md5('tickkut-sample-ev-ev-house')::uuid, 'Sample address (shown only on confirmed tickets)');
insert into public.tiers (event_id, name, price_paise, note, sort) values (md5('tickkut-sample-ev-ev-house')::uuid, 'Entry', 39900, null, 0);
insert into public.sessions (event_id, starts_at, capacity)
  values (md5('tickkut-sample-ev-ev-house')::uuid, (((now() at time zone 'Asia/Kolkata')::date + 6) + time '20:00') at time zone 'Asia/Kolkata', 30);
insert into public.events (id, code, slug, host_id, title, tagline, about, kind, category, city, area, venue_name, venue_is_private, colors,
    duration_min, language, age_limit, learn, included, status, privacy, max_per_booking, guest_questions, announce_text)
  values (md5('tickkut-sample-ev-ev-baking')::uuid, 'b6v2nc3j', 'sourdough-baking-class', md5('tickkut-sample-host-mitti-studio')::uuid, 'Sourdough Baking Class', 'From starter to crusty loaf.', 'Learn to feed a starter, shape and score a loaf. Tap I''m interested and we tell you when the date is out.', 'workshop', 'Food & Cooking', 'Jabalpur',
    'Napier Town', 'Mitti Studio kitchen', false, array['#7c2d12', '#ea580c', '#fed7aa']::text[], 240, 'Hindi / English', '14+', array['Starter care', 'Shaping and scoring']::text[], array['Starter to take home']::text[],
    'coming_soon', 'public', 2, '[]'::jsonb, 'Date announced in January');
insert into public.tiers (event_id, name, price_paise, note, sort) values (md5('tickkut-sample-ev-ev-baking')::uuid, 'Seat', 179900, null, 0);
insert into public.events (id, code, slug, host_id, title, tagline, about, kind, category, city, area, venue_name, venue_is_private, colors,
    duration_min, language, age_limit, learn, included, status, privacy, max_per_booking, guest_questions, announce_text)
  values (md5('tickkut-sample-ev-ev-yoga')::uuid, 'y2k8ws5m', 'sunrise-yoga-by-the-ghat', md5('tickkut-sample-host-narmada-walks')::uuid, 'Sunrise Yoga by the Ghat', 'Slow flow by the Narmada.', 'A gentle morning flow on the ghat steps, for every level.', 'workshop', 'Wellness', 'Jabalpur',
    'Gwarighat', 'Gwarighat', false, array['#155e75', '#0891b2', '#fef9c3']::text[], 75, 'Hindi', 'All ages', array['Breathing', 'Gentle flow']::text[], array['Mat on loan']::text[],
    'coming_soon', 'public', 4, '[]'::jsonb, 'Dates out soon');
insert into public.tiers (event_id, name, price_paise, note, sort) values (md5('tickkut-sample-ev-ev-yoga')::uuid, 'Drop-in', 24900, null, 0);
insert into public.events (id, code, slug, host_id, title, tagline, about, kind, category, city, area, venue_name, venue_is_private, colors,
    duration_min, language, age_limit, learn, included, status, privacy, max_per_booking, guest_questions, announce_text)
  values (md5('tickkut-sample-ev-ev-talk')::uuid, 't4lk7c1r', 'anonymous-talk-circle', md5('tickkut-sample-host-chai-and-verse')::uuid, 'Anonymous Talk Circle', 'Share what is on your mind. No names, no judgement.', 'We all carry things we find hard to say out loud. Write yours down anonymously, then listen to how strangers would handle it. Small group, honest conversations, coffee included.', 'event', 'Meetups', 'Jabalpur',
    'Yadav Colony', 'Chai & Verse reading room, Yadav Colony', false, array['#1e3a5f', '#3b6ea5', '#ffd84d']::text[], 120, 'Hindi / English', '18+', array['Hear different perspectives', 'Share without revealing who you are', 'Meet people over meaningful conversation']::text[], array['Coffee', 'Anonymous problem cards']::text[],
    'published', 'public', 1, '[{"id":"q1","label":"Age group","kind":"choice","required":true,"choices":["18-25","26-30","31 and above"]},{"id":"q2","label":"Which area is your problem about?","kind":"choice","required":true,"choices":["Social situations","Family / personal life","Self-doubt / overthinking","Career / education","Relationships / friendship"],"other":true},{"id":"q3","label":"Have you been to one of our events before?","kind":"yes_no","required":true},{"id":"q4","label":"What interests you most?","kind":"choice","required":false,"choices":["Hearing different perspectives","Sharing without revealing identity","Helping others find solutions","Meeting new people"],"other":true},{"id":"a1","label":"I will respect everyone''s privacy and keep this judgement-free.","kind":"agree","required":true}]'::jsonb, null);
insert into public.tiers (event_id, name, price_paise, note, sort) values (md5('tickkut-sample-ev-ev-talk')::uuid, 'Entry with coffee', 19900, null, 0);
insert into public.sessions (event_id, starts_at, capacity)
  values (md5('tickkut-sample-ev-ev-talk')::uuid, (((now() at time zone 'Asia/Kolkata')::date + 5) + time '18:00') at time zone 'Asia/Kolkata', 20);
commit;
