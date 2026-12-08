# Data requests and data breaches: what to do

Written 2026-12-08 for India's Digital Personal Data Protection (DPDP) Act. Most DPDP duties for Tickkut start on
**13 May 2027**, but follow these steps from launch. This is a working checklist, not legal advice: have a lawyer or CA
review it before paid launch.

## 1. Someone asks to see, correct or delete their data

Requests arrive at hello@tickkut.com (the privacy policy sends people there).

1. **Reply within 2 working days** that you received it. **Finish within 7 days.**
2. **Check it is really them.** Reply only to the email address on their Tickkut account, or ask them to write from it.
3. **Find their data** in the Supabase SQL editor (replace the email):
   ```sql
   select id, full_name, email, phone, created_at from profiles where email = 'person@example.com';
   -- then, with their id:
   select * from bookings where user_id = '<id>';
   select * from interest where user_id = '<id>';
   select * from hosts where profile_id = '<id>';
   ```
4. **"What do you hold about me?"** Send them what those queries show (their own rows only).
5. **"Correct it."** Fix the field in the Table Editor, or tell them to change their name in Account.
6. **"Delete me."**
   - Upcoming paid bookings: tell them deleting cancels those tickets without a refund (or wait until after the event).
   - Clear their details on bookings (the booking record itself stays for accounts):
     ```sql
     update bookings set guest_name = null, guest_phone = null, guest_email = null, answers = '{}'::jsonb where user_id = '<id>';
     delete from email_outbox where booking_id in (select id from bookings where user_id = '<id>');
     delete from interest where user_id = '<id>';
     ```
   - Then delete the sign-in account in **Supabase -> Authentication -> Users -> (their user) -> Delete user**. Their
     profile goes with it; bookings keep only the event, date and amount.
   - **Hosts:** a host with events cannot be deleted while events exist. Pause the host on /admin, cancel or end their
     events, then remove the host row and their phone (`delete from host_contacts where host_id = ...`).
7. **Write it down** in a simple sheet: date asked, who, what they asked, what you did, date finished.
8. **"Stop messages" / withdraw consent:** set `opted_out_at = now()` on their interest rows. Bookings stay.

## 2. Data leaks or might have leaked (a "breach")

Examples: someone outside got into Supabase, a key was posted publicly, a guest list was sent to the wrong person,
a laptop with exported data was lost.

**In the first hour**
1. **Stop it.** Change the leaked key or password at once: Supabase (Project Settings -> API -> roll keys; database
   password), Vercel env vars, Resend API key, Razorpay keys, Google sign-in secret. Remove any public post of it.
2. **Write down** what happened, when you noticed, what data, how many people. Keep screenshots.

**Within 6 hours: CERT-In**
3. Serious cyber incidents (unauthorised access, data leak) must be reported to CERT-In within 6 hours of noticing:
   incident@cert-in.org.in (form at cert-in.org.in). Check the current form and list of incident types there.

**As soon as you can: the people affected**
4. Email each affected person in plain words: what happened, what data, what you have done, what they should do
   (for example watch for fake calls), and how to reach you.

**Data Protection Board (DPDP, from 13 May 2027)**
5. Tell the Data Protection Board of India without delay, then send a detailed report (the DPDP Rules set the time limit
   and the form; check the Board's website, dpb.gov.in or the current address, when it happens).

**After**
6. Fix the cause, note what you changed, and keep the whole record.

## 3. Who does what

| Job | Who |
|---|---|
| Reads hello@tickkut.com and answers data requests | Owner (Mukul) |
| Rolls keys and reports a breach | Owner (Mukul) |
| Grievance officer named in the policies | **Not named yet**: add before paid launch |

## 4. What already protects the data

- Database rules (RLS): each person reads only their own data; host phone numbers and city enquiries only the owner.
- Personal details on bookings are cleared about 90 days after the event; booking emails 90 days after sending;
  "I'm interested" without consent 30 days after the date is announced; city enquiries after 1 year (nightly job).
- Keys live in Supabase Vault and Vercel environment variables, never in the code.
- Data is kept in India (Supabase Mumbai; Vercel functions in Mumbai, `vercel.json` region `bom1`).
- No analytics or ad trackers; accounts are for people aged 18 or over.
