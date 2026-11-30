-- 067: a complete copy of a choir's money records, for safekeeping or for
-- handing over to the next treasurer.
-- Needs migrations 045, 046, 055, 056, 058 and 061.
--
-- One function gathers, for one choir, every payment and what it was counted
-- towards, every contribution and obligation, the choir's own payments to
-- wider units, expenses, opening balances and closed days, the receipts
-- issued (numbers and status; not the signature pictures), the people the
-- records name, and the audit trail. Only people who manage the choir's
-- payments can ask, and each export is itself written to the audit trail.

create or replace function public.choir_backup(p_choir uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  result jsonb;
begin
  if not public.payment_authority(p_choir) then
    raise exception 'Not allowed to export this choir''s records' using errcode = '42501';
  end if;

  select jsonb_build_object(
    'generated_at', now(),
    'choir', (select jsonb_build_object('id', c.id, 'name', c.name, 'parish', c.parish,
                                        'diocese', c.diocese, 'country', c.country)
              from public.choirs c where c.id = p_choir),
    'tables', jsonb_build_object(
      'members', coalesce((
        select jsonb_agg(jsonb_build_object(
          'member_id', cm.id, 'name', coalesce(nullif(u.full_name, ''), ''),
          'registration_number', cm.registration_number, 'status', cm.status))
        from public.choir_members cm left join public.users u on u.id = cm.user_id
        where cm.choir_id = p_choir), '[]'::jsonb),
      'payments', coalesce((
        select jsonb_agg(to_jsonb(p) order by p.payment_date)
        from public.payments p where p.choir_id = p_choir), '[]'::jsonb),
      'payment_allocations', coalesce((
        select jsonb_agg(to_jsonb(a) order by a.created_at)
        from public.payment_allocations a where a.choir_id = p_choir), '[]'::jsonb),
      'contributions', coalesce((
        select jsonb_agg(to_jsonb(c) order by c.due_date nulls last)
        from public.contributions c where c.choir_id = p_choir), '[]'::jsonb),
      'contribution_assignments', coalesce((
        select jsonb_agg(to_jsonb(a))
        from public.contribution_assignments a where a.choir_id = p_choir), '[]'::jsonb),
      'contribution_choir_assignments', coalesce((
        select jsonb_agg(to_jsonb(a))
        from public.contribution_choir_assignments a where a.choir_id = p_choir), '[]'::jsonb),
      'choir_contribution_payments', coalesce((
        select jsonb_agg(to_jsonb(p) order by p.paid_on)
        from public.choir_contribution_payments p where p.choir_id = p_choir), '[]'::jsonb),
      'choir_payment_allocations', coalesce((
        select jsonb_agg(to_jsonb(a) order by a.created_at)
        from public.choir_payment_allocations a where a.choir_id = p_choir), '[]'::jsonb),
      'expenses', coalesce((
        select jsonb_agg(to_jsonb(e) order by e.expense_date)
        from public.expenses e where e.unit_key = 'choir:' || p_choir::text), '[]'::jsonb),
      'cash_openings', coalesce((
        select jsonb_agg(to_jsonb(o))
        from public.cash_openings o where o.account_key = 'choir:' || p_choir::text), '[]'::jsonb),
      'cash_closings', coalesce((
        select jsonb_agg(to_jsonb(c) order by c.closing_date)
        from public.cash_closings c where c.account_key = 'choir:' || p_choir::text), '[]'::jsonb),
      'receipts', coalesce((
        select jsonb_agg(jsonb_build_object(
          'receipt_no', r.receipt_no, 'verify_code', r.verify_code, 'kind', r.kind,
          'payment_id', r.payment_id, 'choir_payment_id', r.choir_payment_id,
          'status', r.status, 'issued_at', r.issued_at, 'reissue_count', r.reissue_count,
          'voided_at', r.voided_at, 'void_reason', r.void_reason) order by r.issued_at)
        from public.payment_receipts r where r.choir_id = p_choir), '[]'::jsonb),
      'audit_trail', coalesce((
        select jsonb_agg(to_jsonb(a) order by a.created_at)
        from public.contribution_audit a where a.choir_id = p_choir), '[]'::jsonb)
    )
  ) into result;

  perform public.write_contribution_audit(
    p_choir, 'export', 'backup', null,
    jsonb_build_object('tables', (select count(*) from jsonb_object_keys(result -> 'tables')))
  );
  return result;
end;
$$;

revoke all on function public.choir_backup(uuid) from public;
grant execute on function public.choir_backup(uuid) to authenticated;

notify pgrst, 'reload schema';
