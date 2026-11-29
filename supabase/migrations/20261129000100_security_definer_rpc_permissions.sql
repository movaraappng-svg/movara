-- Tighten exposed SECURITY DEFINER RPC permissions.
-- Client RPCs remain available to authenticated users; settlement callbacks are
-- backend-only. This migration is intentionally additive and does not touch data.

grant movara_workflow_owner to postgres with set true, inherit false;
set role movara_workflow_owner;

-- wallet_create_paid_ride is a client RPC. Bind the supplied user id to the
-- authenticated JWT so callers cannot debit another customer's wallet.
create or replace function public.wallet_create_paid_ride(
  p_user_id uuid,
  p_pickup_label text,
  p_destination_label text,
  p_pickup_latitude double precision,
  p_pickup_longitude double precision,
  p_destination_latitude double precision,
  p_destination_longitude double precision,
  p_service_level text,
  p_passenger_count integer,
  p_fare_kobo bigint,
  p_city_code text,
  p_scheduled_for timestamp with time zone,
  p_special_instructions text,
  p_surge_multiplier numeric,
  p_airport_surcharge_kobo bigint,
  p_promotion_discount_kobo bigint,
  p_promo_code text,
  p_corporate_code text
)
returns table(id uuid, status public.ride_status, estimated_fare_ngn_kobo bigint, created_at timestamp with time zone)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_wallet public.wallets%rowtype;
  v_balance bigint;
  v_ride public.rides%rowtype;
begin
  if p_user_id is distinct from private.current_user_id() then
    raise exception 'You can only create a wallet ride for your own account' using errcode = '42501';
  end if;
  if not exists(select 1 from public.user_roles where user_id=p_user_id and role='customer')
    or length(btrim(coalesce(p_pickup_label,''))) not between 1 and 300
    or length(btrim(coalesce(p_destination_label,''))) not between 1 and 300
    or p_pickup_latitude not between -90 and 90 or p_destination_latitude not between -90 and 90
    or p_pickup_longitude not between -180 and 180 or p_destination_longitude not between -180 and 180
    or p_service_level not in ('economy','comfort','xl','executive') or p_passenger_count not between 1 and 20
    or p_fare_kobo<=0 or p_city_code !~ '^[A-Z0-9-]{2,24}$' or p_surge_multiplier not between 1 and 3
    or p_airport_surcharge_kobo<0 or p_promotion_discount_kobo<0 then
    raise exception 'Wallet ride details are invalid' using errcode='22023';
  end if;
  select * into v_wallet from public.wallets where user_id=p_user_id for update;
  if not found or v_wallet.status<>'active' then raise exception 'Wallet is unavailable' using errcode='42501'; end if;
  select coalesce(sum(amount_kobo),0)::bigint into v_balance from public.wallet_transactions where wallet_id=v_wallet.id;
  if v_balance<p_fare_kobo then raise exception 'Wallet balance is too low' using errcode='22023'; end if;
  insert into public.rides(customer_id,pickup_label,destination_label,pickup_latitude,pickup_longitude,
    destination_latitude,destination_longitude,service_level,passenger_count,estimated_fare_ngn_kobo,currency,
    scheduled_for,special_instructions,payment_method,status,city_code,surge_multiplier,airport_surcharge_ngn_kobo,
    promotion_discount_ngn_kobo,promo_code,corporate_code)
  values(p_user_id,btrim(p_pickup_label),btrim(p_destination_label),p_pickup_latitude,p_pickup_longitude,
    p_destination_latitude,p_destination_longitude,p_service_level,p_passenger_count,p_fare_kobo,'NGN',
    p_scheduled_for,nullif(btrim(coalesce(p_special_instructions,'')),''),'wallet','requested',p_city_code,
    p_surge_multiplier,p_airport_surcharge_kobo,p_promotion_discount_kobo,nullif(p_promo_code,''),nullif(p_corporate_code,''))
  returning * into v_ride;
  insert into public.wallet_transactions(wallet_id,user_id,amount_kobo,entry_type,reference,memo)
    values(v_wallet.id,p_user_id,-p_fare_kobo,'ride_debit','ride-debit:'||v_ride.id::text,'Wallet payment for ride');
  return query select v_ride.id,v_ride.status,v_ride.estimated_fare_ngn_kobo,v_ride.created_at;
end;
$function$;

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
  public.wallet_finalize_transfer(text, text, text)
from authenticated, anon, public;

grant execute on function
  public.wallet_complete_topup(uuid, text),
  public.wallet_fail_topup(uuid),
  public.wallet_finalize_transfer(text, text, text)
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
      and p.proname not in ('wallet_complete_topup', 'wallet_fail_topup', 'wallet_finalize_transfer')
  loop
    execute pg_catalog.format('grant execute on function %s to authenticated', v_function.signature);
  end loop;
end;
$block$;

reset role;
revoke movara_workflow_owner from postgres;
