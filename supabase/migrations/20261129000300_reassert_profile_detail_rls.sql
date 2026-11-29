-- Reassert owner-scoped RLS policies for role-specific profile detail tables.
-- This also repairs installations where the earlier policy DDL was skipped.
drop policy if exists customer_profile_self on public.customer_profiles;
create policy customer_profile_self on public.customer_profiles
  for all to authenticated
  using (customer_id = (select auth.uid()))
  with check (customer_id = (select auth.uid()));

drop policy if exists driver_profile_details_self on public.driver_profile_details;
create policy driver_profile_details_self on public.driver_profile_details
  for all to authenticated
  using (driver_id = (select auth.uid()))
  with check (driver_id = (select auth.uid()));

drop policy if exists landlord_profile_self on public.landlord_profiles;
create policy landlord_profile_self on public.landlord_profiles
  for all to authenticated
  using (landlord_id = (select auth.uid()))
  with check (landlord_id = (select auth.uid()));
