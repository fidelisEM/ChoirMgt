-- Choir acronym and automatic member IDs.
--
-- Every new choir has an acronym (KTB, KMK...). Several choirs can share one.
-- Each choir gets a number within its acronym, issued in order and never
-- reused: the first KTB choir is KTB-001, the next KTB-002, while the first
-- KMK choir is KMK-001.
--
-- Every new member gets an ID built from that: {ACRONYM}-{CHOIR NUMBER}-
-- {MEMBER NUMBER}, for example KTB-001-0001. Member numbers count up inside
-- each choir. All of it is issued by the database, under a lock, so two people
-- registering at the same moment cannot get the same number, and an issued ID
-- can never be changed.
--
-- Existing choirs and members are left as they are. A member who already has
-- a registration number keeps it. An existing choir gets its acronym once,
-- from its edit screen (the number is issued at that moment); members added
-- after that get the new IDs.

-- ----------------------------------------------------------------- columns
alter table public.choirs
  add column if not exists acronym text,
  add column if not exists choir_number integer,
  add column if not exists member_seq integer not null default 0;

alter table public.choir_members
  add column if not exists member_number integer,
  add column if not exists member_id text;

-- One counter per acronym. Nobody but the functions below touches it, and
-- deleting a choir never lowers it, so a number is not handed out twice.
create table if not exists public.acronym_counters (
  acronym text primary key,
  last_number integer not null default 0
);
alter table public.acronym_counters enable row level security;

alter table public.choirs drop constraint if exists choirs_acronym_format;
alter table public.choirs add constraint choirs_acronym_format
  check (acronym is null or acronym ~ '^[A-Z0-9]{2,8}$');

-- The database refuses a repeat even if the code above were bypassed.
create unique index if not exists choirs_acronym_number_idx
  on public.choirs (acronym, choir_number)
  where acronym is not null and choir_number is not null;

create unique index if not exists choir_members_member_id_idx
  on public.choir_members (member_id)
  where member_id is not null;

create unique index if not exists choir_members_choir_number_idx
  on public.choir_members (choir_id, member_number)
  where member_number is not null;

-- ----------------------------------------------------------------- helpers
-- 7 -> 007 and 12345 -> 12345 (padding never cuts a long number short).
create or replace function public.pad_number(n integer, width integer)
returns text
language sql
immutable
as $$
  select repeat('0', greatest(width - length(n::text), 0)) || n::text;
$$;

-- The next number for this acronym. The single statement locks the counter
-- row, so concurrent callers queue and each gets a different number.
create or replace function public.next_choir_number(p_acronym text)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v integer;
begin
  insert into public.acronym_counters (acronym, last_number)
  values (p_acronym, 1)
  on conflict (acronym)
    do update set last_number = public.acronym_counters.last_number + 1
  returning last_number into v;
  return v;
end;
$$;

revoke all on function public.next_choir_number(text) from public;

-- ------------------------------------------------------------------ choirs
create or replace function public.choirs_assign_code()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    if new.acronym is null or btrim(new.acronym) = '' then
      raise exception 'A choir needs an acronym' using errcode = '23514';
    end if;
    new.acronym := upper(btrim(new.acronym));
    if new.acronym !~ '^[A-Z0-9]{2,8}$' then
      raise exception 'The acronym must be 2 to 8 letters or digits'
        using errcode = '23514';
    end if;
    -- Whatever the app sent, the numbers come from here.
    new.choir_number := public.next_choir_number(new.acronym);
    new.member_seq := 0;
    return new;
  end if;

  -- Update.
  if old.acronym is not null then
    -- Once issued, the acronym and the choir number never change.
    new.acronym := old.acronym;
    new.choir_number := old.choir_number;
  elsif new.acronym is not null and btrim(new.acronym) <> '' then
    -- An existing choir getting its acronym for the first time.
    new.acronym := upper(btrim(new.acronym));
    if new.acronym !~ '^[A-Z0-9]{2,8}$' then
      raise exception 'The acronym must be 2 to 8 letters or digits'
        using errcode = '23514';
    end if;
    new.choir_number := public.next_choir_number(new.acronym);
  else
    new.acronym := null;
    new.choir_number := null;
  end if;

  -- The member counter only goes up.
  new.member_seq := greatest(new.member_seq, old.member_seq);
  return new;
end;
$$;

drop trigger if exists choirs_assign_code on public.choirs;
create trigger choirs_assign_code
  before insert or update on public.choirs
  for each row execute function public.choirs_assign_code();

-- ----------------------------------------------------------------- members
create or replace function public.choir_members_assign_id()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  c record;
  seq integer;
begin
  if tg_op = 'INSERT' then
    -- The app cannot pick these.
    new.member_number := null;
    new.member_id := null;

    select acronym, choir_number into c
    from public.choirs where id = new.choir_id;

    if c.acronym is not null and c.choir_number is not null then
      -- This update locks the choir row: members joining the same choir at
      -- the same moment take turns, each getting the next number.
      update public.choirs
      set member_seq = member_seq + 1
      where id = new.choir_id
      returning member_seq into seq;

      new.member_number := seq;
      new.member_id := c.acronym || '-' || public.pad_number(c.choir_number, 3)
                       || '-' || public.pad_number(seq, 4);
      -- Everything that already shows the registration number now shows it.
      new.registration_number := new.member_id;
    end if;
    return new;
  end if;

  -- Update: an issued ID never changes, and cannot be given to someone else.
  new.member_id := old.member_id;
  new.member_number := old.member_number;
  if old.member_id is not null then
    new.registration_number := old.member_id;
  end if;
  return new;
end;
$$;

drop trigger if exists choir_members_assign_id on public.choir_members;
create trigger choir_members_assign_id
  before insert or update on public.choir_members
  for each row execute function public.choir_members_assign_id();

-- ------------------------------------------------------------- certificates
-- The member's ID is written on the certificate when it is issued.
do $$
begin
  if to_regclass('public.certificates') is not null then
    alter table public.certificates
      add column if not exists member_code text not null default '';
  end if;
end;
$$;

-- ------------------------------------------------- acceptance notification
-- "You have been accepted" now carries the new member ID. The member is added
-- first and the request marked approved after, so the ID already exists here.
create or replace function public.notify_join_request()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  who uuid[];
  person text;
  choir_name text;
  assigned text;
begin
  select name into choir_name from public.choirs where id = new.choir_id;

  if tg_op = 'INSERT' then
    select coalesce(nullif(full_name, ''), email, '') into person
    from public.users where id = new.user_id;
    select coalesce(array_agg(u), '{}'::uuid[]) into who
    from unnest(public.choir_audience(new.choir_id)) as u
    where u <> new.user_id
      and public.choir_can_for(u, new.choir_id, 'approve_join_requests');
    perform public.notify_users(who, new.choir_id, 'join_request',
      'New request to join', coalesce(person, ''), new.id);
  elsif new.status is distinct from old.status
        and new.status in ('approved', 'rejected') then
    select coalesce(m.member_id, nullif(m.registration_number, '')) into assigned
    from public.choir_members m
    where m.choir_id = new.choir_id and m.user_id = new.user_id
    limit 1;
    perform public.notify_users(array[new.user_id], new.choir_id,
      'join_' || new.status, 'Your request to join was answered',
      coalesce(choir_name, '')
        || case when new.status = 'approved' and assigned is not null
                then ' - ' || assigned else '' end,
      new.id);
  end if;
  return new;
end;
$$;

notify pgrst, 'reload schema';
