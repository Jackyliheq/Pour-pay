create extension if not exists pgcrypto;

create type public.app_role as enum ('owner', 'cashier');
create type public.payment_status as enum (
  'pending',
  'paid',
  'expired',
  'failed',
  'cancelled'
);

create table public.cashiers (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(trim(name)) between 1 and 40),
  auth_user_id uuid unique references auth.users(id) on delete set null,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create unique index cashiers_name_ci_unique
  on public.cashiers (lower(name));

create table public.user_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role public.app_role not null,
  cashier_id uuid references public.cashiers(id) on delete set null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  constraint user_profile_cashier_role
    check ((role = 'cashier' and cashier_id is not null) or role = 'owner')
);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  client_uuid uuid unique,
  name text not null check (char_length(trim(name)) between 1 and 100),
  category text not null check (char_length(trim(category)) between 1 and 60),
  price integer not null check (price >= 0),
  image_ref text not null default '',
  is_asset boolean not null default true,
  has_variants boolean not null default true,
  is_available boolean not null default true,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index products_category_availability_idx
  on public.products (category, is_available)
  where deleted_at is null;
create table public.transactions (
  id uuid primary key default gen_random_uuid(),
  client_uuid uuid not null unique,
  invoice_no text not null unique,
  order_type text not null check (order_type in ('TAKEAWAY', 'DINE_IN')),
  customer_name text not null default '',
  customer_age smallint check (customer_age between 1 and 120),
  table_number text not null default '',
  total_amount integer not null check (total_amount > 0),
  payment_method text not null check (payment_method in ('CASH', 'QRIS')),
  cash_received integer not null default 0 check (cash_received >= 0),
  change_amount integer not null default 0 check (change_amount >= 0),
  payment_status public.payment_status not null,
  cashier_id uuid references public.cashiers(id) on delete set null,
  cashier_name_snapshot text not null default '',
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null,
  updated_at timestamptz not null default now(),
  constraint transaction_age_requires_name
    check (customer_age is null or char_length(trim(customer_name)) > 0),
  constraint transaction_cash_values
    check (
      (payment_method = 'CASH' and cash_received >= total_amount
        and change_amount = cash_received - total_amount
        and payment_status = 'paid')
      or
      (payment_method = 'QRIS' and cash_received = 0 and change_amount = 0)
    )
);

create index transactions_created_at_idx
  on public.transactions (created_at desc);
create index transactions_cashier_created_idx
  on public.transactions (cashier_id, created_at desc);

create table public.transaction_items (
  id uuid primary key default gen_random_uuid(),
  transaction_id uuid not null references public.transactions(id) on delete cascade,
  product_id uuid references public.products(id) on delete set null,
  product_name_snapshot text not null,
  variant_summary text not null default '',
  unit_price integer not null check (unit_price >= 0),
  quantity integer not null check (quantity > 0),
  subtotal integer generated always as (unit_price * quantity) stored
);

create index transaction_items_transaction_idx
  on public.transaction_items (transaction_id);

create table public.payments (
  id uuid primary key default gen_random_uuid(),
  transaction_id uuid not null unique references public.transactions(id),
  provider text not null check (provider = 'midtrans'),
  provider_reference text not null unique,
  method text not null check (method = 'qris'),
  amount integer not null check (amount > 0),
  currency text not null default 'IDR' check (currency = 'IDR'),
  status public.payment_status not null default 'pending',
  qr_action_url text not null default '',
  expires_at timestamptz,
  paid_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.sync_operations (
  idempotency_key uuid primary key,
  actor_id uuid not null references auth.users(id),
  operation text not null,
  entity_id uuid,
  result jsonb,
  created_at timestamptz not null default now()
);

create table public.audit_events (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references auth.users(id) on delete set null,
  event_type text not null,
  record_id uuid,
  created_at timestamptz not null default now()
);

create or replace function public.update_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger products_updated_at
before update on public.products
for each row execute function public.update_updated_at();

create trigger payments_updated_at
before update on public.payments
for each row execute function public.update_updated_at();

alter table public.cashiers enable row level security;
alter table public.user_profiles enable row level security;
alter table public.products enable row level security;
alter table public.transactions enable row level security;
alter table public.transaction_items enable row level security;
alter table public.payments enable row level security;
alter table public.sync_operations enable row level security;
alter table public.audit_events enable row level security;

revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;

insert into storage.buckets (id, name, public)
values ('product-images', 'product-images', false)
on conflict (id) do nothing;

create or replace function public.create_cash_transaction(
  p_operation_id uuid,
  p_actor_id uuid,
  p_transaction jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_claimed uuid;
  v_existing public.sync_operations%rowtype;
  v_profile public.user_profiles%rowtype;
  v_cashier public.cashiers%rowtype;
  v_transaction_id uuid;
  v_client_uuid uuid := (p_transaction->>'client_uuid')::uuid;
  v_invoice_no text := p_transaction->>'invoice_no';
  v_total integer := (p_transaction->>'total_amount')::integer;
  v_created_at timestamptz := (p_transaction->>'created_at')::timestamptz;
  v_items jsonb := p_transaction->'items';
  v_result jsonb;
begin
  insert into public.sync_operations (idempotency_key, actor_id, operation)
  values (p_operation_id, p_actor_id, 'create_cash_transaction')
  on conflict (idempotency_key) do nothing
  returning idempotency_key into v_claimed;

  if v_claimed is null then
    select * into v_existing
    from public.sync_operations
    where idempotency_key = p_operation_id;
    if v_existing.actor_id <> p_actor_id
      or v_existing.operation <> 'create_cash_transaction' then
      raise exception 'idempotency key conflict';
    end if;
    return v_existing.result;
  end if;

  select * into v_profile
  from public.user_profiles
  where id = p_actor_id and is_active;
  if not found then
    raise exception 'active user profile required';
  end if;

  if v_profile.role = 'cashier' then
    if v_profile.cashier_id is null
      or v_profile.cashier_id::text is distinct from p_transaction->>'cashier_id' then
      raise exception 'cashier profile mismatch';
    end if;
    select * into v_cashier from public.cashiers
    where id = v_profile.cashier_id and is_active;
  elsif p_transaction->>'cashier_id' is not null then
    select * into v_cashier from public.cashiers
    where id = (p_transaction->>'cashier_id')::uuid and is_active;
  end if;

  if p_transaction->>'cashier_id' is not null and not found then
    raise exception 'active cashier required';
  end if;
  if jsonb_typeof(v_items) <> 'array' or jsonb_array_length(v_items) = 0 then
    raise exception 'at least one transaction item is required';
  end if;
  if coalesce((
    select sum((item->>'unit_price')::integer * (item->>'quantity')::integer)
    from jsonb_array_elements(v_items) item
  ), 0) <> v_total then
    raise exception 'transaction item total mismatch';
  end if;
  if (p_transaction->>'cash_received')::integer < v_total
    or (p_transaction->>'change_amount')::integer <>
      (p_transaction->>'cash_received')::integer - v_total then
    raise exception 'cash amount mismatch';
  end if;

  insert into public.transactions (
    client_uuid, invoice_no, order_type, customer_name, customer_age,
    table_number, total_amount, payment_method, cash_received, change_amount,
    payment_status, cashier_id, cashier_name_snapshot, created_by, created_at
  ) values (
    v_client_uuid, v_invoice_no, p_transaction->>'order_type',
    case when v_created_at < now() - interval '365 days'
      then '' else coalesce(p_transaction->>'customer_name', '') end,
    case when v_created_at < now() - interval '365 days'
      then null else nullif(p_transaction->>'customer_age', 'null')::smallint end,
    coalesce(p_transaction->>'table_number', ''), v_total, 'CASH',
    (p_transaction->>'cash_received')::integer,
    (p_transaction->>'change_amount')::integer, 'paid',
    v_cashier.id,
    case when v_profile.role = 'owner'
      then coalesce(v_cashier.name, p_transaction->>'cashier_name', '')
      else coalesce(v_cashier.name, '')
    end,
    p_actor_id, v_created_at
  ) returning id into v_transaction_id;

  insert into public.transaction_items (
    transaction_id, product_id, product_name_snapshot, variant_summary,
    unit_price, quantity
  )
  select
    v_transaction_id,
    nullif(item->>'product_id', 'null')::uuid,
    item->>'product_name',
    coalesce(item->>'variant_summary', ''),
    (item->>'unit_price')::integer,
    (item->>'quantity')::integer
  from jsonb_array_elements(v_items) item;

  v_result := jsonb_build_object(
    'id', v_transaction_id,
    'client_uuid', v_client_uuid,
    'invoice_no', v_invoice_no,
    'payment_status', 'paid'
  );
  update public.sync_operations
  set entity_id = v_transaction_id, result = v_result
  where idempotency_key = p_operation_id;
  insert into public.audit_events (actor_id, event_type, record_id)
  values (p_actor_id, 'cash_transaction_created', v_transaction_id);
  return v_result;
end;
$$;

create or replace function public.create_qris_payment(
  p_operation_id uuid,
  p_actor_id uuid,
  p_transaction jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_claimed uuid;
  v_existing public.sync_operations%rowtype;
  v_profile public.user_profiles%rowtype;
  v_cashier public.cashiers%rowtype;
  v_transaction_id uuid;
  v_payment_id uuid;
  v_client_uuid uuid := (p_transaction->>'client_uuid')::uuid;
  v_invoice_no text := p_transaction->>'invoice_no';
  v_total integer := (p_transaction->>'total_amount')::integer;
  v_created_at timestamptz := (p_transaction->>'created_at')::timestamptz;
  v_items jsonb := p_transaction->'items';
  v_result jsonb;
begin
  insert into public.sync_operations (idempotency_key, actor_id, operation)
  values (p_operation_id, p_actor_id, 'create_qris_payment')
  on conflict (idempotency_key) do nothing
  returning idempotency_key into v_claimed;

  if v_claimed is null then
    select * into v_existing from public.sync_operations
    where idempotency_key = p_operation_id;
    if v_existing.actor_id <> p_actor_id
      or v_existing.operation <> 'create_qris_payment' then
      raise exception 'idempotency key conflict';
    end if;
    return v_existing.result;
  end if;

  select * into v_profile from public.user_profiles
  where id = p_actor_id and is_active;
  if not found then
    raise exception 'active user profile required';
  end if;

  if v_profile.role = 'cashier' then
    if v_profile.cashier_id is null
      or v_profile.cashier_id::text is distinct from p_transaction->>'cashier_id' then
      raise exception 'cashier profile mismatch';
    end if;
    select * into v_cashier from public.cashiers
    where id = v_profile.cashier_id and is_active;
  elsif p_transaction->>'cashier_id' is not null then
    select * into v_cashier from public.cashiers
    where id = (p_transaction->>'cashier_id')::uuid and is_active;
  end if;

  if p_transaction->>'cashier_id' is not null and not found then
    raise exception 'active cashier required';
  end if;
  if jsonb_typeof(v_items) <> 'array' or jsonb_array_length(v_items) = 0 then
    raise exception 'at least one transaction item is required';
  end if;
  if coalesce((
    select sum((item->>'unit_price')::integer * (item->>'quantity')::integer)
    from jsonb_array_elements(v_items) item
  ), 0) <> v_total then
    raise exception 'transaction item total mismatch';
  end if;

  insert into public.transactions (
    client_uuid, invoice_no, order_type, customer_name, customer_age,
    table_number, total_amount, payment_method, cash_received, change_amount,
    payment_status, cashier_id, cashier_name_snapshot, created_by, created_at
  ) values (
    v_client_uuid, v_invoice_no, p_transaction->>'order_type',
    case when v_created_at < now() - interval '365 days'
      then '' else coalesce(p_transaction->>'customer_name', '') end,
    case when v_created_at < now() - interval '365 days'
      then null else nullif(p_transaction->>'customer_age', 'null')::smallint end,
    coalesce(p_transaction->>'table_number', ''), v_total, 'QRIS', 0, 0,
    'pending', v_cashier.id,
    case when v_profile.role = 'owner'
      then coalesce(v_cashier.name, p_transaction->>'cashier_name', '')
      else coalesce(v_cashier.name, '')
    end,
    p_actor_id, v_created_at
  ) returning id into v_transaction_id;

  insert into public.transaction_items (
    transaction_id, product_id, product_name_snapshot, variant_summary,
    unit_price, quantity
  )
  select
    v_transaction_id,
    nullif(item->>'product_id', 'null')::uuid,
    item->>'product_name',
    coalesce(item->>'variant_summary', ''),
    (item->>'unit_price')::integer,
    (item->>'quantity')::integer
  from jsonb_array_elements(v_items) item;

  insert into public.payments (
    transaction_id, provider, provider_reference, method, amount
  ) values (v_transaction_id, 'midtrans', v_invoice_no, 'qris', v_total)
  returning id into v_payment_id;

  v_result := jsonb_build_object(
    'id', v_payment_id,
    'transaction_id', v_transaction_id,
    'provider_reference', v_invoice_no,
    'amount', v_total,
    'status', 'pending',
    'qr_action_url', ''
  );
  update public.sync_operations
  set entity_id = v_transaction_id, result = v_result
  where idempotency_key = p_operation_id;
  insert into public.audit_events (actor_id, event_type, record_id)
  values (p_actor_id, 'qris_payment_created', v_transaction_id);
  return v_result;
end;
$$;

create or replace function public.complete_qris_creation(
  p_payment_id uuid,
  p_qr_action_url text,
  p_expires_at timestamptz
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_payment public.payments%rowtype;
begin
  update public.payments
  set qr_action_url = p_qr_action_url, expires_at = p_expires_at
  where id = p_payment_id and status = 'pending' and qr_action_url = ''
  returning * into v_payment;
  if not found then
    select * into v_payment from public.payments where id = p_payment_id;
  end if;
  if not found then
    raise exception 'payment not found';
  end if;
  update public.sync_operations
  set result = coalesce(result, '{}'::jsonb) || jsonb_build_object(
    'qr_action_url', v_payment.qr_action_url,
    'expires_at', v_payment.expires_at
  )
  where entity_id = v_payment.transaction_id
    and operation = 'create_qris_payment';
  return jsonb_build_object(
    'id', v_payment.id,
    'transaction_id', v_payment.transaction_id,
    'provider_reference', v_payment.provider_reference,
    'amount', v_payment.amount,
    'status', v_payment.status,
    'qr_action_url', v_payment.qr_action_url,
    'expires_at', v_payment.expires_at
  );
end;
$$;

create or replace function public.fail_qris_creation(p_payment_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_transaction_id uuid;
begin
  update public.payments
  set status = 'failed'
  where id = p_payment_id and status = 'pending' and qr_action_url = ''
  returning transaction_id into v_transaction_id;
  if v_transaction_id is not null then
    update public.transactions set payment_status = 'failed'
    where id = v_transaction_id;
  end if;
end;
$$;

create or replace function public.apply_midtrans_status(
  p_order_id text,
  p_amount integer,
  p_status text,
  p_fraud_status text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_payment public.payments%rowtype;
  v_next_status public.payment_status;
begin
  select * into v_payment from public.payments
  where provider_reference = p_order_id and provider = 'midtrans'
  for update;
  if not found or v_payment.amount <> p_amount then
    raise exception 'payment reference or amount mismatch';
  end if;

  v_next_status := case
    when p_status in ('settlement', 'capture') and coalesce(p_fraud_status, 'accept') = 'accept' then 'paid'
    when p_status = 'capture' and p_fraud_status = 'challenge' then 'pending'
    when p_status = 'expire' then 'expired'
    when p_status = 'cancel' then 'cancelled'
    when p_status in ('deny', 'failure') or coalesce(p_fraud_status, '') = 'deny' then 'failed'
    when p_status = 'pending' then 'pending'
    else null
  end;
  if v_next_status is null then
    raise exception 'unsupported Midtrans status';
  end if;

  if v_payment.status <> 'paid' and (
    v_payment.status = 'pending' or v_next_status = 'paid'
  ) then
    update public.payments
    set status = v_next_status,
        paid_at = case when v_next_status = 'paid' then now() else paid_at end
    where id = v_payment.id;
    update public.transactions
    set payment_status = v_next_status
    where id = v_payment.transaction_id;
    insert into public.audit_events (event_type, record_id)
    values ('midtrans_status_' || v_next_status::text, v_payment.transaction_id);
  end if;
end;
$$;

create or replace function public.purge_expired_customer_data()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_count integer;
begin
  update public.transactions
  set customer_name = '', customer_age = null
  where created_at < now() - interval '365 days'
    and (customer_name <> '' or customer_age is not null);
  get diagnostics v_count = row_count;
  if v_count > 0 then
    insert into public.audit_events (event_type)
    values ('customer_data_retention_purge');
  end if;
  return v_count;
end;
$$;

revoke all on function public.create_cash_transaction(uuid, uuid, jsonb) from public, anon, authenticated;
revoke all on function public.create_qris_payment(uuid, uuid, jsonb) from public, anon, authenticated;
revoke all on function public.complete_qris_creation(uuid, text, timestamptz) from public, anon, authenticated;
revoke all on function public.fail_qris_creation(uuid) from public, anon, authenticated;
revoke all on function public.apply_midtrans_status(text, integer, text, text) from public, anon, authenticated;
revoke all on function public.purge_expired_customer_data() from public, anon, authenticated;
grant execute on function public.create_cash_transaction(uuid, uuid, jsonb) to service_role;
grant execute on function public.create_qris_payment(uuid, uuid, jsonb) to service_role;
grant execute on function public.complete_qris_creation(uuid, text, timestamptz) to service_role;
grant execute on function public.fail_qris_creation(uuid) to service_role;
grant execute on function public.apply_midtrans_status(text, integer, text, text) to service_role;
grant execute on function public.purge_expired_customer_data() to service_role;
