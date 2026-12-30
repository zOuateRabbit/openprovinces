-- The forum: topics and their posts, by the game's players. See
-- docs/DESIGN.md (Forum).
--
-- Everyone reads it, visitors without an account too; writing needs one.
-- Nobody touches these tables: the app reads and writes through the
-- functions below, which show a name the player chose, never an email or
-- an account's id.

-- Who writes: an account, under its name.
create table openprovinces.forum_members (
  user_id uuid primary key references auth.users (id) on delete cascade,
  name text not null
    check (name ~ '^[[:alnum:]][[:alnum:] _-]{1,18}[[:alnum:]]$'),
  blocked boolean not null default false,  -- may read, not write
  created_at timestamptz not null default now()
);
-- "Pierre" and "pierre" are the same name.
create unique index forum_members_name
  on openprovinces.forum_members (lower(name));

create table openprovinces.forum_topics (
  id bigint generated always as identity primary key,
  -- null: the account is gone; its words stay, without a name
  author uuid references openprovinces.forum_members (user_id) on delete set null,
  category text not null check (category in ('help', 'ideas', 'bugs', 'talk')),
  title text not null check (length(title) between 3 and 120),
  pinned boolean not null default false,
  locked boolean not null default false,   -- no more replies
  created_at timestamptz not null default now(),
  last_post_at timestamptz not null default now()
);
create index forum_topics_order
  on openprovinces.forum_topics (pinned desc, last_post_at desc);

create table openprovinces.forum_posts (
  id bigint generated always as identity primary key,
  topic_id bigint not null
    references openprovinces.forum_topics (id) on delete cascade,
  author uuid references openprovinces.forum_members (user_id) on delete set null,
  body text not null check (length(body) between 1 and 5000),
  created_at timestamptz not null default now(),
  deleted boolean not null default false   -- kept, but no longer shown
);
create index forum_posts_topic on openprovinces.forum_posts (topic_id, id);
create index forum_posts_author on openprovinces.forum_posts (author, created_at);

-- Closed to all but the server, for moderation.
alter table openprovinces.forum_members enable row level security;
alter table openprovinces.forum_topics enable row level security;
alter table openprovinces.forum_posts enable row level security;
grant select, update, delete on openprovinces.forum_members,
  openprovinces.forum_topics, openprovinces.forum_posts to openprovinces_server;
create policy server_all on openprovinces.forum_members
  for all to openprovinces_server using (true) with check (true);
create policy server_all on openprovinces.forum_topics
  for all to openprovinces_server using (true) with check (true);
create policy server_all on openprovinces.forum_posts
  for all to openprovinces_server using (true) with check (true);

-- The signed-in player's name; null if they haven't chosen one.
create function openprovinces.forum_name() returns text
language sql stable security definer set search_path = ''
as $$
  select m.name from openprovinces.forum_members m where m.user_id = auth.uid()
$$;

-- Chooses it, once and for all (so nobody passes for someone else later).
create function openprovinces.forum_choose_name(wanted text) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;
  insert into openprovinces.forum_members (user_id, name)
  values (auth.uid(), trim(wanted));
exception
  when check_violation or not_null_violation then
    raise exception 'A name has 3 to 20 letters, digits, spaces, - or _.';
  when unique_violation then
    if openprovinces.forum_name() is not null then
      raise exception 'You already have a name.';
    end if;
    raise exception 'This name is taken.';
end
$$;

-- The topics, the last written in first (pinned ones before), 50 at a time;
-- of one category, or all (null).
create function openprovinces.forum_topics(only_category text, skip int)
returns table (
  id bigint, category text, title text, author text, pinned boolean,
  locked boolean, last_post_at timestamptz, posts bigint
)
language sql stable security definer set search_path = ''
as $$
  select t.id, t.category, t.title, m.name, t.pinned, t.locked, t.last_post_at,
    (select count(*) from openprovinces.forum_posts p
     where p.topic_id = t.id and not p.deleted)
  from openprovinces.forum_topics t
  left join openprovinces.forum_members m on m.user_id = t.author
  where only_category is null or t.category = only_category
  order by t.pinned desc, t.last_post_at desc, t.id desc
  limit 50 offset greatest(skip, 0)
$$;

-- A topic's posts, the oldest first, 50 at a time. A deleted one keeps its
-- place, without its words.
create function openprovinces.forum_posts(topic bigint, skip int)
returns table (
  id bigint, author text, mine boolean, body text, created_at timestamptz,
  deleted boolean
)
language sql stable security definer set search_path = ''
as $$
  select p.id, m.name, coalesce(p.author = auth.uid(), false),
    case when p.deleted then '' else p.body end, p.created_at, p.deleted
  from openprovinces.forum_posts p
  left join openprovinces.forum_members m on m.user_id = p.author
  where p.topic_id = topic
  order by p.id
  limit 50 offset greatest(skip, 0)
$$;

-- Throws unless the signed-in player may write now: with a name, not
-- blocked, and at most 10 posts in 10 minutes. (For the functions below.)
create function openprovinces.forum_may_write() returns void
language plpgsql security definer set search_path = ''
as $$
declare
  is_blocked boolean;
begin
  -- Locks the player's own row: two posts at once are counted in turn.
  select m.blocked into is_blocked
  from openprovinces.forum_members m where m.user_id = auth.uid() for update;
  if not found then
    raise exception 'Choose a name first.';
  end if;
  if is_blocked then
    raise exception 'You can''t write on the forum any more.';
  end if;
  if (select count(*) from openprovinces.forum_posts p
      where p.author = auth.uid()
        and p.created_at > now() - interval '10 minutes') >= 10 then
    raise exception 'That is a lot of posts: wait a few minutes.';
  end if;
end
$$;

-- A new topic with its first post; gives its id.
create function openprovinces.forum_new_topic(
  in_category text, new_title text, first_post text
) returns bigint
language plpgsql security definer set search_path = ''
as $$
declare
  new_id bigint;
begin
  perform openprovinces.forum_may_write();
  insert into openprovinces.forum_topics (author, category, title)
  values (auth.uid(), in_category, trim(new_title))
  returning id into new_id;
  insert into openprovinces.forum_posts (topic_id, author, body)
  values (new_id, auth.uid(), trim(first_post));
  return new_id;
exception when check_violation or not_null_violation then
  raise exception 'A topic needs a title (3 to 120 characters) and a text (5000 at most).';
end
$$;

-- A reply in a topic.
create function openprovinces.forum_reply(topic bigint, reply text)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  perform openprovinces.forum_may_write();
  update openprovinces.forum_topics t set last_post_at = now()
  where t.id = topic and not t.locked;
  if not found then
    raise exception 'This topic is closed.';
  end if;
  insert into openprovinces.forum_posts (topic_id, author, body)
  values (topic, auth.uid(), trim(reply));
exception when check_violation or not_null_violation then
  raise exception 'A reply has 1 to 5000 characters.';
end
$$;

-- Takes back one's own post.
create function openprovinces.forum_delete_post(post bigint) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  update openprovinces.forum_posts p set deleted = true
  where p.id = post and p.author = auth.uid();
  if not found then
    raise exception 'Not your post.';
  end if;
end
$$;

revoke execute on function
  openprovinces.forum_name(),
  openprovinces.forum_choose_name(text),
  openprovinces.forum_topics(text, int),
  openprovinces.forum_posts(bigint, int),
  openprovinces.forum_may_write(),
  openprovinces.forum_new_topic(text, text, text),
  openprovinces.forum_reply(bigint, text),
  openprovinces.forum_delete_post(bigint)
from public;
grant execute on function
  openprovinces.forum_name(),
  openprovinces.forum_choose_name(text),
  openprovinces.forum_topics(text, int),
  openprovinces.forum_posts(bigint, int),
  openprovinces.forum_new_topic(text, text, text),
  openprovinces.forum_reply(bigint, text),
  openprovinces.forum_delete_post(bigint)
to authenticated;

-- Visitors: these two only (no table, and no other function, is theirs).
grant usage on schema openprovinces to anon;
grant execute on function
  openprovinces.forum_topics(text, int),
  openprovinces.forum_posts(bigint, int)
to anon;
