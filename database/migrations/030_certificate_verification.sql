-- Certificate verification. Each certificate gets a random verification code;
-- the QR code on the printed certificate carries it. Anyone, signed in or not,
-- can check a code and sees only the name, choir, wording and date.
--
-- The code is random so that certificates cannot be found by counting up the
-- certificate numbers (CERT-2026-00001, 00002...).
alter table public.certificates add column if not exists verify_code text;

update public.certificates
set verify_code = substr(md5(random()::text || id::text), 1, 12)
where verify_code is null;

alter table public.certificates
  alter column verify_code set default substr(md5(random()::text || clock_timestamp()::text), 1, 12);
alter table public.certificates
  alter column verify_code set not null;

create unique index if not exists certificates_verify_code_key
  on public.certificates (verify_code);

create or replace function public.verify_certificate(p_code text)
returns table (
  holder_name text,
  choir_name text,
  title text,
  kind text,
  issued_on date,
  certificate_no text
)
language sql
stable
security definer
set search_path = public
as $$
  select u.full_name, ch.name, c.title, c.kind, c.issued_on, c.certificate_no
  from public.certificates c
  join public.users u on u.id = c.user_id
  join public.choirs ch on ch.id = c.choir_id
  where c.verify_code = lower(trim(p_code))
  limit 1;
$$;

revoke all on function public.verify_certificate(text) from public;
grant execute on function public.verify_certificate(text) to anon, authenticated;

notify pgrst, 'reload schema';
