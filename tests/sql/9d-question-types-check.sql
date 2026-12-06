-- Host questions v3: tick-any checkboxes, paragraph answers, and a host-set limit for short answers.
do $$
declare
  qs jsonb := '[{"id":"m","label":"What do you play?","kind":"multi","required":true,"choices":["Guitar","Drums","Vocals"],"other":true},
                {"id":"l","label":"Tell us about you","kind":"long","required":false},
                {"id":"s","label":"Nickname","kind":"text","required":false,"max":12}]';
  a jsonb;
begin
  if not public.valid_guest_questions(qs) then raise exception 'FAIL new question types refused'; end if;
  if public.valid_guest_questions('[{"id":"s","label":"Nickname","kind":"text","required":false,"max":500}]') then raise exception 'FAIL max 500 allowed'; end if;
  if public.valid_guest_questions('[{"id":"m","label":"Pick some","kind":"multi","required":false,"choices":["Only one"]}]') then raise exception 'FAIL multi with one choice allowed'; end if;
  if public.valid_guest_questions('[{"id":"l","label":"Notes","kind":"long","required":false,"max":20}]') then raise exception 'FAIL max on a paragraph allowed'; end if;
  a := public.clean_answers(qs, '{"m":["Vocals","Guitar","Other: Flute"],"l":"I love music.","s":"Mukku"}');
  if a ->> 'm' <> 'Guitar, Vocals, Other: Flute' then raise exception 'FAIL ticks saved as %', a ->> 'm'; end if;
  if a ->> 'l' <> 'I love music.' or a ->> 's' <> 'Mukku' then raise exception 'FAIL text answers not kept'; end if;
  begin perform public.clean_answers(qs, '{"m":[]}'); raise exception 'FAIL required ticks skipped';
  exception when raise_exception then if sqlerrm <> 'answer_required' then raise; end if; end;
  begin perform public.clean_answers(qs, '{"m":["Piano"]}'); raise exception 'FAIL a made-up tick saved';
  exception when raise_exception then if sqlerrm <> 'answer_invalid' then raise; end if; end;
  begin perform public.clean_answers(qs, '{"m":["Drums"],"s":"Thirteen chars"}'); raise exception 'FAIL short answer over the host limit saved';
  exception when raise_exception then if sqlerrm <> 'answer_invalid' then raise; end if; end;
  begin perform public.clean_answers(qs, jsonb_build_object('m', '["Drums"]'::jsonb, 'l', repeat('x', 1001))); raise exception 'FAIL paragraph over 1000 saved';
  exception when raise_exception then if sqlerrm <> 'answer_invalid' then raise; end if; end;
  begin perform public.clean_answers('[{"id":"t","label":"Insta ID","kind":"text","required":false}]', jsonb_build_object('t', repeat('x', 81))); raise exception 'FAIL old short answers lost their 80 limit';
  exception when raise_exception then if sqlerrm <> 'answer_invalid' then raise; end if; end;
  raise notice 'PASS tick-any, paragraph and short-answer limits are checked';
end $$;
