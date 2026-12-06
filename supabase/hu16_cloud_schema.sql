create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

create or replace function private.is_sync_client()
returns boolean
language sql
stable
set search_path = ''
as $$
  select coalesce((auth.jwt() -> 'app_metadata' ->> 'sync_client')::boolean, false)
$$;

create table if not exists private.sync_clock (
  id boolean primary key default true check (id),
  last_stamp timestamptz not null
);

insert into private.sync_clock (id, last_stamp)
values (true, clock_timestamp())
on conflict (id) do nothing;

revoke all on private.sync_clock from public, anon, authenticated;

create or replace function private.next_sync_stamp()
returns timestamptz
language sql
security definer
set search_path = ''
as $$
  update private.sync_clock
  set last_stamp = greatest(clock_timestamp(), last_stamp + interval '1 microsecond')
  where id
  returning last_stamp;
$$;

revoke all on function private.next_sync_stamp() from public, anon;
grant execute on function private.next_sync_stamp() to authenticated;

create or replace function private.sync_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := date_trunc('second', coalesce(new.updated_at, now()));
  if tg_op = 'UPDATE' then
    new.id := old.id;
    if new.updated_at < old.updated_at then
      return null;
    end if;
    if new.updated_at = old.updated_at
       and (to_jsonb(new) - 'synced_at' - 'updated_at')
           is distinct from (to_jsonb(old) - 'synced_at' - 'updated_at') then
      new.updated_at := greatest(
        date_trunc('second', now()),
        old.updated_at + interval '1 second'
      );
    end if;
  end if;
  new.synced_at := private.next_sync_stamp();
  return new;
end
$$;

create or replace function private.audit_logs_append_only()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'audit_logs is append-only';
end
$$;

create or replace function private.audit_logs_stamp()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := date_trunc('second', coalesce(new.updated_at, now()));
  new.synced_at := private.next_sync_stamp();
  return new;
end
$$;

create or replace function private.touch_parent()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  execute format(
    'update public.%I set synced_at = private.next_sync_stamp() where id = $1',
    tg_argv[0]
  ) using (to_jsonb(new) ->> tg_argv[1])::uuid;
  return null;
end
$$;

create table public.users (
  id uuid primary key default gen_random_uuid(),
  username text not null unique,
  email text not null unique,
  password_hash text not null,
  is_active boolean not null default true,
  mfa_enabled boolean not null default false,
  mfa_secret text,
  dark_mode boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp()
);

create table public.roles (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp()
);

create table public.user_roles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id),
  role_id uuid not null references public.roles (id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp(),
  unique (user_id, role_id)
);

create table public.modules (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp()
);

create table public.module_permissions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id),
  module_id uuid not null references public.modules (id),
  can_create boolean not null default false,
  can_read boolean not null default false,
  can_update boolean not null default false,
  can_delete boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp(),
  unique (user_id, module_id)
);

create table public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  description text,
  image_key text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp()
);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  category_id uuid not null references public.categories (id),
  name text not null unique,
  description text,
  image_key text,
  price_a numeric(14, 2) not null,
  price_b numeric(14, 2) not null,
  production_cost numeric(14, 2),
  stock integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp()
);

create table public.units (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  type text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp()
);

create table public.materials (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  description text,
  unit_id uuid not null references public.units (id),
  stock double precision not null default 0,
  price_per_unit numeric(14, 2) not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp()
);

create table public.product_materials (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products (id),
  material_id uuid not null references public.materials (id),
  quantity_used double precision not null,
  is_canceled boolean not null default false,
  canceled_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp(),
  unique (product_id, material_id)
);

create table public.locations (
  id uuid primary key default gen_random_uuid(),
  city text not null,
  country text not null,
  description text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp()
);

create table public.suppliers (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  contact_info text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp()
);

create table public.clients (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  contact_info text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp()
);

create table public.events (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  location_id uuid references public.locations (id),
  start_date timestamptz not null,
  end_date timestamptz,
  notes text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp()
);

create table public.sales (
  id uuid primary key default gen_random_uuid(),
  client_id uuid references public.clients (id),
  location_id uuid references public.locations (id),
  event_id uuid references public.events (id),
  total_amount numeric(14, 2) not null,
  discount numeric(14, 2) not null default 0,
  final_amount numeric(14, 2) not null,
  date timestamptz not null,
  notes text,
  is_canceled boolean not null default false,
  canceled_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp()
);

create table public.sale_items (
  id uuid primary key default gen_random_uuid(),
  sale_id uuid not null references public.sales (id),
  product_id uuid not null references public.products (id),
  quantity integer not null,
  unit_price numeric(14, 2) not null,
  price_type text not null default 'A',
  subtotal numeric(14, 2) not null,
  is_removed boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp()
);

create table public.purchases (
  id uuid primary key default gen_random_uuid(),
  supplier_id uuid references public.suppliers (id),
  location_id uuid references public.locations (id),
  event_id uuid references public.events (id),
  is_material boolean not null default true,
  description text,
  total_amount numeric(14, 2) not null,
  date timestamptz not null,
  notes text,
  is_canceled boolean not null default false,
  canceled_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp()
);

create table public.purchase_items (
  id uuid primary key default gen_random_uuid(),
  purchase_id uuid not null references public.purchases (id),
  material_id uuid not null references public.materials (id),
  quantity double precision not null,
  unit_price numeric(14, 2) not null,
  subtotal numeric(14, 2) not null,
  is_removed boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp()
);

create table public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references public.users (id),
  actor_name text,
  module_name text not null,
  action text not null,
  entity_type text,
  record_id uuid,
  record_label text,
  old_value json,
  new_value json,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  synced_at timestamptz not null default clock_timestamp()
);

create index user_roles_role_id_idx on public.user_roles (role_id);
create index module_permissions_module_id_idx on public.module_permissions (module_id);
create index products_category_id_idx on public.products (category_id);
create index materials_unit_id_idx on public.materials (unit_id);
create index product_materials_material_id_idx on public.product_materials (material_id);
create index events_location_id_idx on public.events (location_id);
create index sales_client_id_idx on public.sales (client_id);
create index sales_location_id_idx on public.sales (location_id);
create index sales_event_id_idx on public.sales (event_id);
create index sale_items_sale_id_idx on public.sale_items (sale_id);
create index sale_items_product_id_idx on public.sale_items (product_id);
create index purchases_supplier_id_idx on public.purchases (supplier_id);
create index purchases_location_id_idx on public.purchases (location_id);
create index purchases_event_id_idx on public.purchases (event_id);
create index purchase_items_purchase_id_idx on public.purchase_items (purchase_id);
create index purchase_items_material_id_idx on public.purchase_items (material_id);
create index audit_logs_user_id_idx on public.audit_logs (user_id);
create index audit_logs_created_at_idx on public.audit_logs (created_at);

do $$
declare
  t text;
begin
  foreach t in array array[
    'users', 'roles', 'user_roles', 'modules', 'module_permissions',
    'categories', 'products', 'units', 'materials', 'product_materials',
    'locations', 'suppliers', 'clients', 'events', 'sales', 'sale_items',
    'purchases', 'purchase_items', 'audit_logs'
  ] loop
    execute format('create index %I on public.%I (synced_at, id)', t || '_synced_at_idx', t);
    execute format('alter table public.%I enable row level security', t);
    execute format('alter table public.%I force row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format(
      'create policy %I on public.%I for select to authenticated using ((select private.is_sync_client()))',
      t || '_sync_select', t
    );
    execute format(
      'create policy %I on public.%I for insert to authenticated with check ((select private.is_sync_client()))',
      t || '_sync_insert', t
    );
    if t = 'audit_logs' then
      execute format('grant select, insert on public.%I to authenticated', t);
      execute format(
        'create trigger audit_logs_stamp before insert on public.%I for each row execute function private.audit_logs_stamp()',
        t
      );
      execute format(
        'create trigger audit_logs_no_update before update or delete on public.%I for each row execute function private.audit_logs_append_only()',
        t
      );
      execute format(
        'create trigger audit_logs_no_truncate before truncate on public.%I for each statement execute function private.audit_logs_append_only()',
        t
      );
    else
      execute format('grant select, insert, update on public.%I to authenticated', t);
      execute format(
        'create policy %I on public.%I for update to authenticated using ((select private.is_sync_client())) with check ((select private.is_sync_client()))',
        t || '_sync_update', t
      );
      execute format(
        'create trigger sync_guard before insert or update on public.%I for each row execute function private.sync_guard()',
        t
      );
    end if;
  end loop;
end
$$;

create trigger sale_items_touch_sale after insert or update on public.sale_items
for each row execute function private.touch_parent('sales', 'sale_id');

create trigger purchase_items_touch_purchase after insert or update on public.purchase_items
for each row execute function private.touch_parent('purchases', 'purchase_id');

create or replace function public.sync_push_sale(p_sale jsonb, p_items jsonb)
returns boolean
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v public.sales;
  n integer;
begin
  if not private.is_sync_client() then
    raise exception 'not allowed';
  end if;
  v := jsonb_populate_record(null::public.sales, p_sale);
  insert into public.sales (
    id, client_id, location_id, event_id, total_amount, discount,
    final_amount, date, notes, is_canceled, canceled_at, created_at, updated_at
  ) values (
    v.id, v.client_id, v.location_id, v.event_id, v.total_amount, v.discount,
    v.final_amount, v.date, v.notes, v.is_canceled, v.canceled_at,
    v.created_at, v.updated_at
  )
  on conflict (id) do update set
    client_id = excluded.client_id,
    location_id = excluded.location_id,
    event_id = excluded.event_id,
    total_amount = excluded.total_amount,
    discount = excluded.discount,
    final_amount = excluded.final_amount,
    date = excluded.date,
    notes = excluded.notes,
    is_canceled = excluded.is_canceled,
    canceled_at = excluded.canceled_at,
    created_at = excluded.created_at,
    updated_at = excluded.updated_at;
  get diagnostics n = row_count;
  if n = 0 then
    return false;
  end if;
  update public.sale_items
  set is_removed = true
  where sale_id = v.id
    and not is_removed
    and id not in (
      select (e ->> 'id')::uuid from jsonb_array_elements(p_items) e
    );
  insert into public.sale_items (
    id, sale_id, product_id, quantity, unit_price, price_type, subtotal,
    is_removed, created_at, updated_at
  )
  select r.id, v.id, r.product_id, r.quantity, r.unit_price,
    coalesce(r.price_type, 'A'), r.subtotal, false,
    coalesce(r.created_at, now()), coalesce(r.updated_at, now())
  from jsonb_populate_recordset(null::public.sale_items, p_items) r
  on conflict (id) do update set
    sale_id = excluded.sale_id,
    product_id = excluded.product_id,
    quantity = excluded.quantity,
    unit_price = excluded.unit_price,
    price_type = excluded.price_type,
    subtotal = excluded.subtotal,
    is_removed = false,
    created_at = excluded.created_at,
    updated_at = excluded.updated_at;
  return true;
end
$$;

create or replace function public.sync_push_purchase(p_purchase jsonb, p_items jsonb)
returns boolean
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v public.purchases;
  n integer;
begin
  if not private.is_sync_client() then
    raise exception 'not allowed';
  end if;
  v := jsonb_populate_record(null::public.purchases, p_purchase);
  insert into public.purchases (
    id, supplier_id, location_id, event_id, is_material, description,
    total_amount, date, notes, is_canceled, canceled_at, created_at, updated_at
  ) values (
    v.id, v.supplier_id, v.location_id, v.event_id, v.is_material,
    v.description, v.total_amount, v.date, v.notes, v.is_canceled,
    v.canceled_at, v.created_at, v.updated_at
  )
  on conflict (id) do update set
    supplier_id = excluded.supplier_id,
    location_id = excluded.location_id,
    event_id = excluded.event_id,
    is_material = excluded.is_material,
    description = excluded.description,
    total_amount = excluded.total_amount,
    date = excluded.date,
    notes = excluded.notes,
    is_canceled = excluded.is_canceled,
    canceled_at = excluded.canceled_at,
    created_at = excluded.created_at,
    updated_at = excluded.updated_at;
  get diagnostics n = row_count;
  if n = 0 then
    return false;
  end if;
  update public.purchase_items
  set is_removed = true
  where purchase_id = v.id
    and not is_removed
    and id not in (
      select (e ->> 'id')::uuid from jsonb_array_elements(p_items) e
    );
  insert into public.purchase_items (
    id, purchase_id, material_id, quantity, unit_price, subtotal,
    is_removed, created_at, updated_at
  )
  select r.id, v.id, r.material_id, r.quantity, r.unit_price, r.subtotal,
    false, coalesce(r.created_at, now()), coalesce(r.updated_at, now())
  from jsonb_populate_recordset(null::public.purchase_items, p_items) r
  on conflict (id) do update set
    purchase_id = excluded.purchase_id,
    material_id = excluded.material_id,
    quantity = excluded.quantity,
    unit_price = excluded.unit_price,
    subtotal = excluded.subtotal,
    is_removed = false,
    created_at = excluded.created_at,
    updated_at = excluded.updated_at;
  return true;
end
$$;

revoke all on function public.sync_push_sale(jsonb, jsonb) from public, anon;
revoke all on function public.sync_push_purchase(jsonb, jsonb) from public, anon;
grant execute on function public.sync_push_sale(jsonb, jsonb) to authenticated;
grant execute on function public.sync_push_purchase(jsonb, jsonb) to authenticated;
revoke all on function private.is_sync_client() from public, anon;
grant execute on function private.is_sync_client() to authenticated;

insert into storage.buckets (id, name, public, file_size_limit)
values ('images', 'images', false, 10485760);

create policy images_sync_select on storage.objects
for select to authenticated
using (bucket_id = 'images' and (select private.is_sync_client()));

create policy images_sync_insert on storage.objects
for insert to authenticated
with check (bucket_id = 'images' and (select private.is_sync_client()));
