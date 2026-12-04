-- Host questions, version 2 (2026-12-05). Still optional and off by default.
-- New: up to 8 questions (was 5); a "choice" question may add "other": true (an "Other: type your own" box);
-- new kind "agree": a rule the guest must tick before booking (e.g. "I will respect everyone's privacy").
-- Up to 3 "agree" ticks, which do not count toward the 8, and they are always required.
-- Never sensitive data (ID numbers, bank details, passwords, religion, caste, health), in labels or choices.
create or replace function public.valid_guest_questions(q jsonb) returns boolean
language plpgsql immutable set search_path = public as $$
declare
  x jsonb;
  asks int := 0;
  agrees int := 0;
  blocked text := '(aadhaa?r|\mpan\M|passport|voter|bank|account n|ifsc|\mupi\M|card n|cvv|password|\motp\M|\mpin\M|religio|caste|medical|disease|pregnan)';
begin
  if jsonb_typeof(q) <> 'array' then return false; end if;
  for x in select * from jsonb_array_elements(q) loop
    if jsonb_typeof(x) <> 'object'
      or coalesce(length(trim(x ->> 'id')), 0) not between 1 and 20
      or coalesce(length(trim(x ->> 'label')), 0) not between 3 and 160
      or coalesce(x ->> 'kind', '') not in ('yes_no', 'text', 'number', 'choice', 'agree')
      or jsonb_typeof(x -> 'required') is distinct from 'boolean'
      or (x ->> 'kind' = 'agree' and (x ->> 'required')::boolean is not true)
      or (x ->> 'kind' = 'choice' and (jsonb_typeof(x -> 'choices') is distinct from 'array'
          or jsonb_array_length(x -> 'choices') not between 2 and 8))
      or (x ? 'other' and (x ->> 'kind' <> 'choice' or jsonb_typeof(x -> 'other') is distinct from 'boolean'))
      or (x ->> 'label') ~* blocked
      or (x ->> 'kind' = 'choice' and exists (select 1 from jsonb_array_elements_text(x -> 'choices') c where c ~* blocked or length(trim(c)) not between 1 and 60))
    then return false; end if;
    if x ->> 'kind' = 'agree' then agrees := agrees + 1; else asks := asks + 1; end if;
  end loop;
  return asks <= 8 and agrees <= 3;
end;
$$;
