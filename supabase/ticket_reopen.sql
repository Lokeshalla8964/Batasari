-- ============================================================
-- REOPEN A TICKET WHEN THE TRAVELLER WRITES BACK
-- ============================================================
--
-- Required before anything auto-resolves tickets, and worth having
-- regardless.
--
-- Today a resolved ticket stays resolved no matter what the traveller
-- does. They can reply "that didn't answer my question" and the ticket
-- sits in Resolved where nobody is looking. With a human closing
-- tickets that is merely bad; with a model closing them it is the
-- whole risk of the feature - the entire safety argument for letting
-- an assistant resolve anything rests on the traveller being able to
-- say "no" and be heard.
--
-- So: any message from the traveller on a resolved or closed ticket
-- puts it back in the queue.

create or replace function public.reopen_ticket_on_user_reply()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
begin
  -- Staff replies and internal notes do not reopen anything: an agent
  -- adding a note to a closed ticket is filing, not reopening.
  if new.from_staff = true or new.internal = true then
    return new;
  end if;

  update public.support_tickets
  set status = 'open',
      updated_at = now()
  where id = new.ticket_id
    and status in ('resolved', 'closed');

  return new;
end;
$$;

drop trigger if exists reopen_ticket_on_user_reply_trg on public.ticket_messages;

create trigger reopen_ticket_on_user_reply_trg
  after insert on public.ticket_messages
  for each row execute function public.reopen_ticket_on_user_reply();

-- Confirm.
select tgname from pg_trigger
where tgrelid = 'public.ticket_messages'::regclass and not tgisinternal;
