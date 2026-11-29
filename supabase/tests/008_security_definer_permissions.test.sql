create extension if not exists pgtap with schema extensions;
begin;
select plan(10);

select ok(not exists (
  select 1
  from pg_catalog.pg_proc p
  join pg_catalog.pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.prosecdef
    and pg_catalog.has_function_privilege('anon', p.oid, 'EXECUTE')
), 'no public SECURITY DEFINER RPC remains executable by anon');

select ok(not has_function_privilege('anon','public.admin_wallet_adjustment(uuid,bigint,text,text)','EXECUTE'),
  'anonymous users cannot invoke wallet administration');
select ok(has_function_privilege('authenticated','public.admin_wallet_adjustment(uuid,bigint,text,text)','EXECUTE'),
  'signed-in callers retain the role-checked wallet administration RPC');
select ok(has_function_privilege('authenticated','public.wallet_balance(uuid)','EXECUTE'),
  'signed-in users retain the caller-scoped wallet balance RPC');

select ok(not has_function_privilege('authenticated','public.wallet_complete_topup(uuid,text)','EXECUTE'),
  'clients cannot settle wallet top ups');
select ok(not has_function_privilege('authenticated','public.wallet_fail_topup(uuid)','EXECUTE'),
  'clients cannot fail wallet top ups');
select ok(not has_function_privilege('authenticated','public.wallet_finalize_transfer(text,text,text)','EXECUTE'),
  'clients cannot finalize payout transfers');
select ok(has_function_privilege('service_role','public.wallet_finalize_transfer(text,text,text)','EXECUTE'),
  'trusted backend services can finalize payout transfers');

select ok(not exists (
  select 1 from pg_catalog.pg_proc p
  join pg_catalog.pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname='wallet_create_paid_ride'
    and has_function_privilege('authenticated',p.oid,'EXECUTE')
), 'clients cannot directly create wallet-paid rides');
select ok(exists (
  select 1 from pg_catalog.pg_proc p
  join pg_catalog.pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname='wallet_create_paid_ride'
    and has_function_privilege('service_role',p.oid,'EXECUTE')
), 'trusted request-ride backend can create wallet-paid rides');

select * from finish();
rollback;
