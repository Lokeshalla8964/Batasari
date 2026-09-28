-- Applied as migration user_blocks. See the migration for the full
-- text: the user_blocks table (own rows only), is_blocked_between(),
-- my_hidden_user_ids(), a trigger refusing join requests across a
-- block, and open_direct_squad() refusing direct chats across a block.
create table public.user_blocks (
  blocker_id uuid not null references auth.users(id) on delete cascade,
  blocked_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);
