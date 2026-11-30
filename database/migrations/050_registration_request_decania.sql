-- 050: let a choir registration request carry the choir's decania, so the new
-- choir starts with its full place (country, diocese, decania, parish).
alter table public.choir_registration_requests
  add column if not exists decania text not null default '';
