-- Avoid recursive RLS evaluation when dispute visibility needs to check ride parties.
-- The helper is private, SECURITY DEFINER, and returns only a boolean for auth.uid().
create or replace function private.is_current_user_ride_party(p_ride_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.rides r
    where r.id = p_ride_id
      and (r.customer_id = (select auth.uid())
        or r.driver_id = (select auth.uid()))
  );
$$;
revoke all on function private.is_current_user_ride_party(uuid) from public, anon;
grant execute on function private.is_current_user_ride_party(uuid) to authenticated;

drop policy if exists disputes_read_parties_admin on public.disputes;
create policy disputes_read_parties_admin on public.disputes
  for select to authenticated using (
    opened_by = (select auth.uid())
    or (select private.has_role('administrator'))
    or exists (
      select 1 from public.property_viewings v
      where v.id = property_viewing_id
        and (v.tenant_id = (select auth.uid())
          or v.landlord_id = (select auth.uid()))
    )
    or (ride_id is not null
      and (select private.is_current_user_ride_party(ride_id)))
  );

-- Reassert the intended client-facing property workflow RPC grants after the
-- SECURITY DEFINER permission normalization migration.
grant execute on function public.confirm_property_viewing(uuid),
  public.open_connection_fee_dispute(uuid, text),
  public.resolve_connection_fee_dispute(uuid, boolean, text)
to authenticated;
