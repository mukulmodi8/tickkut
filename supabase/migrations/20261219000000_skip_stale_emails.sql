-- Don't send a "confirmed" or "reminder" email for a booking that is no longer confirmed (the guest gave the ticket
-- back, or the date was called off, before the email went out). Such emails are marked status_code = 0 (skipped).
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

create or replace function public.send_outbox_email(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_o public.email_outbox%rowtype;
  v_key text;
  v_from text;
begin
  select * into v_o from public.email_outbox where id = p_id and sent_at is null and request_id is null and tries < 3 for update skip locked;
  if not found then return; end if;
  if v_o.kind <> 'cancelled' and not exists (select 1 from public.bookings b where b.id = v_o.booking_id and b.status = 'confirmed') then
    update public.email_outbox set status_code = 0, tries = 3 where id = p_id;
    return;
  end if;
  select decrypted_secret into v_key from vault.decrypted_secrets where name = 'resend_api_key' order by created_at desc limit 1;
  if coalesce(v_key, '') = '' then return; end if;
  select email_from into v_from from public.app_settings limit 1;
  begin
    update public.email_outbox set tries = tries + 1, request_id = net.http_post(
      url => 'https://api.resend.com/emails',
      body => jsonb_build_object('from', v_from, 'to', jsonb_build_array(v_o.to_email), 'subject', v_o.subject,
        'text', v_o.body_text, 'html', v_o.body_html),
      headers => jsonb_build_object('Authorization', 'Bearer ' || v_key, 'Content-Type', 'application/json'),
      timeout_milliseconds => 10000)
    where id = p_id;
  exception when others then
    raise warning 'booking email % not sent: %', p_id, sqlerrm;
  end;
end;
$$;

revoke execute on function public.send_outbox_email(bigint) from public, anon, authenticated;
