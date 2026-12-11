-- Fereshte Land: per-color inventory migration
-- Run this once in Supabase SQL Editor before using the updated website/admin panel.
-- Existing aggregate product stock is intentionally NOT divided automatically:
-- assign the real quantity to each color in the admin panel after this migration.

create table if not exists public.product_color_stock (
  product_id uuid not null references public.products(id) on delete cascade,
  color text not null,
  stock integer not null default 0 check (stock >= 0),
  updated_at timestamptz not null default now(),
  primary key (product_id, color)
);

alter table public.product_color_stock enable row level security;

drop policy if exists "Admins manage product color stock" on public.product_color_stock;
create policy "Admins manage product color stock"
on public.product_color_stock
for all to authenticated
using (public.is_admin())
with check (public.is_admin());

drop policy if exists "Anyone can view active product color stock" on public.product_color_stock;
create policy "Anyone can view active product color stock"
on public.product_color_stock
for select to anon, authenticated
using (
  exists (
    select 1 from public.products p
    where p.id = product_color_stock.product_id
      and p.is_active = true
  )
);

grant select on public.product_color_stock to anon, authenticated;
grant insert, update, delete on public.product_color_stock to authenticated;

-- Create zeroed rows for every current color. Existing stock is preserved in
-- products.stock until the owner allocates it accurately among the colors.
insert into public.product_color_stock (product_id, color, stock)
select p.id, c.color, 0
from public.products p
cross join lateral unnest(
  case
    when coalesce(array_length(p.colors, 1), 0) = 0 then array['بدون رنگ']::text[]
    else p.colors
  end
) as c(color)
on conflict (product_id, color) do nothing;

alter table public.orders
  add column if not exists stock_deducted boolean not null default false;

create or replace function public.sync_order_stock()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  item jsonb;
  v_product_id uuid;
  v_color text;
  v_qty integer;
  v_remaining integer;
begin
  -- Deduct once when an order becomes confirmed.
  if new.status = 'confirmed'
     and coalesce(new.stock_deducted, false) = false then

    for item in
      select value from jsonb_array_elements(coalesce(new.items, '[]'::jsonb))
    loop
      v_product_id := nullif(item->>'product_id', '')::uuid;
      v_color := coalesce(nullif(btrim(item->>'color'), ''), 'بدون رنگ');
      v_qty := greatest(coalesce(nullif(item->>'qty', '')::integer, 1), 1);

      if v_product_id is null then
        raise exception 'شناسه محصول در یکی از اقلام سفارش موجود نیست؛ موجودی تغییر نکرد.';
      end if;

      -- Serialize stock changes for this product, including different colors.
      perform 1
      from public.products
      where id = v_product_id
      for update;

      if not found then
        raise exception 'محصول سفارش دیگر وجود ندارد؛ موجودی تغییر نکرد.';
      end if;

      -- The conditional UPDATE is atomic: concurrent orders cannot oversell.
      update public.product_color_stock
      set stock = stock - v_qty, updated_at = now()
      where product_id = v_product_id
        and color = v_color
        and stock >= v_qty
      returning stock into v_remaining;

      if not found then
        raise exception 'موجودی رنگ "%" برای یکی از محصولات کافی نیست یا این رنگ در پنل تعریف نشده است.', v_color;
      end if;

      update public.products p
      set stock = coalesce((
        select sum(s.stock)::integer
        from public.product_color_stock s
        where s.product_id = v_product_id
      ), 0)
      where p.id = v_product_id;
    end loop;

    update public.orders set stock_deducted = true where id = new.id;

  -- Restore exactly the same colors when a deducted order is cancelled.
  elsif new.status = 'cancelled'
        and coalesce(new.stock_deducted, false) = true then

    for item in
      select value from jsonb_array_elements(coalesce(new.items, '[]'::jsonb))
    loop
      v_product_id := nullif(item->>'product_id', '')::uuid;
      v_color := coalesce(nullif(btrim(item->>'color'), ''), 'بدون رنگ');
      v_qty := greatest(coalesce(nullif(item->>'qty', '')::integer, 1), 1);

      if v_product_id is null then
        raise exception 'شناسه محصول در یکی از اقلام سفارش موجود نیست؛ موجودی بازگردانده نشد.';
      end if;

      -- Use the same per-product lock for restorations.
      perform 1
      from public.products
      where id = v_product_id
      for update;

      if not found then
        raise exception 'محصول سفارش دیگر وجود ندارد؛ موجودی بازگردانده نشد.';
      end if;

      insert into public.product_color_stock (product_id, color, stock, updated_at)
      values (v_product_id, v_color, v_qty, now())
      on conflict (product_id, color)
      do update set stock = public.product_color_stock.stock + excluded.stock,
                    updated_at = now();

      update public.products p
      set stock = coalesce((
        select sum(s.stock)::integer
        from public.product_color_stock s
        where s.product_id = v_product_id
      ), 0)
      where p.id = v_product_id;
    end loop;

    update public.orders set stock_deducted = false where id = new.id;
  end if;

  return new;
end;
$$;

-- Recreate the trigger against the replacement function, avoiding duplicate
-- stock triggers left by earlier setup attempts.
do $$
declare
  t record;
begin
  for t in
    select tgname
    from pg_trigger
    where tgrelid = 'public.orders'::regclass
      and not tgisinternal
      and tgfoid = 'public.sync_order_stock()'::regprocedure
  loop
    execute format('drop trigger if exists %I on public.orders', t.tgname);
  end loop;
end;
$$;

create trigger trg_sync_order_stock
after insert or update of status on public.orders
for each row
execute function public.sync_order_stock();
