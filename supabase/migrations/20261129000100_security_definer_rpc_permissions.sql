-- Tighten exposed SECURITY DEFINER RPC permissions.
-- Client RPCs remain available to authenticated users; settlement callbacks are
-- backend-only. This migration is intentionally additive and does not touch data.

grant movara_workflow_owner to postgres with set true, inherit false;
set role movara_workflow_owner;

-- Revoke the implicit PUBLIC grant as well as direct anon grants on every
-- SECURITY DEFINER RPC currently exposed to anon in public.
do $block$
declare
  v_function record;
begin
  for v_function in
    select p.oid::regprocedure as signature
    from pg_catalog.pg_proc p
    join pg_catalog.pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.prosecdef
      and pg_catalog.has_function_privilege('anon', p.oid, 'EXECUTE')
  loop
    execute pg_catalog.format('revoke execute on function %s from public, anon', v_function.signature);
  end loop;
end;
$block$;

-- These routines are only invoked by trusted payment/transfer Edge Functions.
revoke execute on function
  public.wallet_complete_topup(uuid, text),
  public.wallet_fail_topup(uuid),
  public.wallet_finalize_transfer(text, text, text),
  public.wallet_create_paid_ride(uuid, text, text, double precision, double precision, double precision, double precision, text, integer, bigint, text, timestamp with time zone, text, numeric, bigint, bigint, text, text)
from authenticated, anon, public;

grant execute on function
  public.wallet_complete_topup(uuid, text),
  public.wallet_fail_topup(uuid),
  public.wallet_finalize_transfer(text, text, text),
  public.wallet_create_paid_ride(uuid, text, text, double precision, double precision, double precision, double precision, text, integer, bigint, text, timestamp with time zone, text, numeric, bigint, bigint, text, text)
to service_role;

-- All other previously anonymous SECURITY DEFINER application RPCs require a
-- signed-in caller. Their in-function ownership/role checks remain in place.
do $block$
declare
  v_function record;
begin
  for v_function in
    select p.oid::regprocedure as signature
    from pg_catalog.pg_proc p
    join pg_catalog.pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.prosecdef
      and pg_catalog.has_function_privilege('authenticated', p.oid, 'EXECUTE') = false
      and p.proname not in ('wallet_complete_topup', 'wallet_fail_topup', 'wallet_finalize_transfer', 'wallet_create_paid_ride')
  loop
    execute pg_catalog.format('grant execute on function %s to authenticated', v_function.signature);
  end loop;
end;
$block$;

reset role;
revoke movara_workflow_owner from postgres;
