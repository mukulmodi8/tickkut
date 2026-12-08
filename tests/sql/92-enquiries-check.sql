-- Enquiry form checks: anyone can send one, it is checked and rate-limited, only the owner reads them.
reset role;

set role anon;

do $$ begin
  perform public.submit_enquiry('Bhopal', 'Neha Arts', '98765 43210', '', 'Pottery workshops', 'Weekends only', 'We use these details only to reply to you.');
  perform public.submit_enquiry('Indore', 'Ravi', '098765 12345', 'Ravi@Example.com', 'Board game nights', 'Monthly game nights for 20 people', 'We use these details only to reply to you.');
  raise notice 'PASS a visitor can send an enquiry';
end $$;

do $$ begin
  begin
    perform public.submit_enquiry('Bhopal', 'Neha', '', 'neha@example.com', 'Pottery', 'Weekend classes', 'consent');
    raise exception 'FAIL enquiry without a phone accepted';
  exception when raise_exception then if sqlerrm <> 'phone_required' then raise; end if; end;
  begin
    perform public.submit_enquiry('Bhopal', 'Neha', '9876543210', '', 'Pottery', '  ', 'consent');
    raise exception 'FAIL enquiry without a plan accepted';
  exception when raise_exception then if sqlerrm <> 'plan_required' then raise; end if; end;
  begin
    perform public.submit_enquiry('Bhopal', 'Neha', '12345', '', 'Pottery', 'Weekend classes', 'consent');
    raise exception 'FAIL bad phone accepted';
  exception when raise_exception then if sqlerrm <> 'bad_phone' then raise; end if; end;
  begin
    perform public.submit_enquiry('Bhopal', 'Neha', '9876543210', 'not-an-email', 'Pottery', 'Weekend classes', 'consent');
    raise exception 'FAIL bad email accepted';
  exception when raise_exception then if sqlerrm <> 'bad_email' then raise; end if; end;
  begin
    perform public.submit_enquiry('Bhopal', 'N', '9876543210', '', 'Pottery', 'Weekend classes', 'consent');
    raise exception 'FAIL one-letter name accepted';
  exception when raise_exception then if sqlerrm <> 'bad_input' then raise; end if; end;
  raise notice 'PASS enquiries are checked';
end $$;

do $$ begin
  perform public.submit_enquiry('Bhopal', 'Neha Arts', '+91 98765 43210', '', 'Pottery', 'Weekend classes', 'consent');
  perform public.submit_enquiry('Bhopal', 'Neha Arts', '9876543210', '', 'Pottery', 'Weekend classes', 'consent');
  begin
    perform public.submit_enquiry('Bhopal', 'Neha Arts', '9876543210', '', 'Pottery', 'Weekend classes', 'consent');
    raise exception 'FAIL fourth enquiry in a day accepted';
  exception when raise_exception then if sqlerrm <> 'too_many' then raise; end if; end;
  raise notice 'PASS enquiries are rate-limited';
end $$;

do $$ begin
  perform * from public.enquiries;
  raise exception 'FAIL anon read enquiries';
exception when insufficient_privilege then raise notice 'PASS visitors cannot read enquiries';
end $$;

reset role;

set role authenticated;

select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

do $$ begin
  if exists (select 1 from public.enquiries) then raise exception 'FAIL a guest can read enquiries'; end if;
  raise notice 'PASS only the owner reads enquiries';
end $$;

reset role;

do $$ begin
  if (select phone from public.enquiries where name = 'Neha Arts' limit 1) <> '+919876543210' then raise exception 'FAIL phone not saved as +91'; end if;
  if (select email from public.enquiries where name = 'Ravi') <> 'ravi@example.com' then raise exception 'FAIL email not cleaned'; end if;
  update public.enquiries set created_at = now() - interval '400 days' where name = 'Ravi';
  perform public.purge_personal_data();
  if exists (select 1 from public.enquiries where name = 'Ravi') then raise exception 'FAIL old enquiry not deleted'; end if;
  raise notice 'PASS enquiries saved cleanly and deleted after a year';
end $$;
