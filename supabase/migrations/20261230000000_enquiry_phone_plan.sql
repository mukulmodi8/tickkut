-- City enquiries (2026-12-09): the mobile number and "Tell us about your plan" are now required, so the owner can
-- always call or WhatsApp the person and knows what they want to host. Email stays optional.
-- Older enquiries that have only an email stay as they are (the table rules do not change).
-- Same as 20261205020000_enquiries.sql otherwise; create or replace keeps who may run it (anon and authenticated).
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

create or replace function public.submit_enquiry(p_city text, p_name text, p_phone text, p_email text, p_hosts_what text,
  p_message text, p_consent_text text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_phone text := regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g');
  v_email text := nullif(lower(trim(coalesce(p_email, ''))), '');
begin
  if v_phone = '' then raise exception 'phone_required'; end if;
  if length(v_phone) = 12 and v_phone like '91%' then v_phone := substr(v_phone, 3); end if;
  if length(v_phone) = 11 and v_phone like '0%' then v_phone := substr(v_phone, 2); end if;
  if v_phone !~ '^[6-9][0-9]{9}$' then raise exception 'bad_phone'; end if;
  if v_email is not null and v_email !~ '^[^@\s]+@[^@\s]+\.[a-z]{2,}$' then raise exception 'bad_email'; end if;
  if coalesce(length(trim(p_message)), 0) < 2 then raise exception 'plan_required'; end if;
  if coalesce(length(trim(p_name)), 0) not between 2 and 60 or coalesce(length(trim(p_hosts_what)), 0) not between 2 and 120
     or coalesce(length(trim(p_city)), 0) not between 2 and 40 or length(p_message) > 500
     or coalesce(length(trim(p_consent_text)), 0) = 0 then
    raise exception 'bad_input';
  end if;
  if (select count(*) from public.enquiries where created_at > now() - interval '1 day'
        and (phone = '+91' || v_phone or (v_email is not null and email = v_email))) >= 3
     or (select count(*) from public.enquiries where created_at > now() - interval '1 hour') >= 300 then
    raise exception 'too_many';
  end if;
  insert into public.enquiries (city, name, phone, email, hosts_what, message, user_id, consent_text)
  values (trim(p_city), trim(p_name), '+91' || v_phone, v_email, trim(p_hosts_what), trim(p_message), auth.uid(), trim(p_consent_text));
end;
$$;
