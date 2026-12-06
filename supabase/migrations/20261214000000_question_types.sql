-- Host questions, version 3 (2026-12-06): two new answer types and a host-set limit for short answers.
-- "multi": tick any of the host's choices (2 to 8, optional "Other"); saved as one line, "A, B, Other: x".
-- "long": a paragraph, up to 1000 characters (plain text, no formatting).
-- "text" may carry "max": the most characters (10 to 200); without it the limit stays 80.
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
      or coalesce(x ->> 'kind', '') not in ('yes_no', 'text', 'long', 'number', 'choice', 'multi', 'agree')
      or jsonb_typeof(x -> 'required') is distinct from 'boolean'
      or (x ->> 'kind' = 'agree' and (x ->> 'required')::boolean is not true)
      or (x ->> 'kind' in ('choice', 'multi') and (jsonb_typeof(x -> 'choices') is distinct from 'array'
          or jsonb_array_length(x -> 'choices') not between 2 and 8))
      or (x ? 'other' and (x ->> 'kind' not in ('choice', 'multi') or jsonb_typeof(x -> 'other') is distinct from 'boolean'))
      or (x ? 'max' and (x ->> 'kind' <> 'text' or jsonb_typeof(x -> 'max') is distinct from 'number'
          or (x ->> 'max') !~ '^[0-9]+$' or (x ->> 'max')::int not between 10 and 200))
      or (x ->> 'label') ~* blocked
      or (x ->> 'kind' in ('choice', 'multi') and exists (select 1 from jsonb_array_elements_text(x -> 'choices') c where c ~* blocked or length(trim(c)) not between 1 and 60))
    then return false; end if;
    if x ->> 'kind' = 'agree' then agrees := agrees + 1; else asks := asks + 1; end if;
  end loop;
  return asks <= 8 and agrees <= 3;
end;
$$;

create or replace function public.clean_answers(p_questions jsonb, p_answers jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare
  q jsonb;
  v jsonb;
  t text;
  v_picks text[];
  v_out jsonb := '{}'::jsonb;
begin
  if p_answers is null or jsonb_typeof(p_answers) <> 'object' then p_answers := '{}'::jsonb; end if;
  for q in select * from jsonb_array_elements(coalesce(p_questions, '[]'::jsonb)) loop
    v := p_answers -> (q ->> 'id');
    if q ->> 'kind' = 'agree' then
      if v is distinct from 'true'::jsonb then raise exception 'answer_required'; end if;
      v_out := v_out || jsonb_build_object(q ->> 'id', true);
      continue;
    end if;
    if q ->> 'kind' = 'multi' then
      if v is not null and jsonb_typeof(v) not in ('array', 'null') then raise exception 'answer_invalid'; end if;
      select coalesce(array_agg(distinct trim(c)), '{}') into v_picks
      from jsonb_array_elements_text(case when jsonb_typeof(v) = 'array' then v else '[]'::jsonb end) c where trim(c) <> '';
      if cardinality(v_picks) = 0 then
        if (q ->> 'required')::boolean then raise exception 'answer_required'; end if;
        continue;
      end if;
      if cardinality(v_picks) > 9 or exists (select 1 from unnest(v_picks) p
           where not exists (select 1 from jsonb_array_elements_text(q -> 'choices') c where c = p)
             and not (coalesce((q ->> 'other')::boolean, false) and p ~ '^Other: .{1,60}$')) then
        raise exception 'answer_invalid';
      end if;
      -- keep the host's order, with "Other: ..." last
      select string_agg(p, ', ' order by coalesce((select o.n from jsonb_array_elements_text(q -> 'choices') with ordinality o(c, n) where o.c = p), 99), p)
        into t from unnest(v_picks) p;
      v_out := v_out || jsonb_build_object(q ->> 'id', t);
      continue;
    end if;
    t := case when jsonb_typeof(v) = 'string' then trim(v #>> '{}') when jsonb_typeof(v) = 'number' then v::text else '' end;
    if t = '' then
      if (q ->> 'required')::boolean then raise exception 'answer_required'; end if;
      continue;
    end if;
    if q ->> 'kind' = 'yes_no' and t not in ('Yes', 'No') then raise exception 'answer_invalid'; end if;
    if q ->> 'kind' = 'number' and (t !~ '^[0-9]{1,4}$') then raise exception 'answer_invalid'; end if;
    if q ->> 'kind' = 'text' and length(t) > coalesce((q ->> 'max')::int, 80) then raise exception 'answer_invalid'; end if;
    if q ->> 'kind' = 'long' and length(t) > 1000 then raise exception 'answer_invalid'; end if;
    if q ->> 'kind' = 'choice' and not (
         exists (select 1 from jsonb_array_elements_text(q -> 'choices') c where c = t)
         or (coalesce((q ->> 'other')::boolean, false) and t ~ '^Other: .{1,60}$')) then
      raise exception 'answer_invalid';
    end if;
    v_out := v_out || jsonb_build_object(q ->> 'id', t);
  end loop;
  return v_out;
end;
$$;

revoke execute on function public.clean_answers(jsonb, jsonb) from public, anon, authenticated;
