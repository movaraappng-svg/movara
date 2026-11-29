-- Tighten exposed SECURITY DEFINER RPC permissions without broadening
-- access to unrelated/internal functions.
grant movara_workflow_owner to postgres with set true, inherit false;
set role movara_workflow_owner;

do $block$
declare
  v_function record;
begin
  -- Work only on functions that are currently executable by anon. For normal
  -- app RPCs, retain authenticated access; provider settlement stays backend-only.
  for v_function in
    select p.oid::regprocedure as signature, p.proname
    from pg_catalog.pg_proc p
    join pg_catalog.pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.prosecdef
      and pg_catalog.has_function_privilege('anon', p.oid, 'EXECUTE')
  loop
    execute pg_catalog.format(
      'revoke execute on function %s from public, anon',
      v_function.signature
    );

    if v_function.proname in (
      'wallet_complete_topup',
      'wallet_fail_topup',
      'wallet_finalize_transfer',
      'wallet_create_paid_ride'
    ) then
      execute pg_catalog.format(
        'revoke execute on function %s from authenticated',
        v_function.signature
      );
      execute pg_catalog.format(
        'grant execute on function %s to service_role',
        v_function.signature
      );
    else
      execute pg_catalog.format(
        'grant execute on function %s to authenticated',
        v_function.signature
      );
    end if;
  end loop;
end;
$block$;

reset role;
revoke movara_workflow_owner from postgres;
