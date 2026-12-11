-- Fereshte Land: strengthen per-color stock against concurrent confirmations.
-- Run once in Supabase SQL Editor. This replaces only the existing trigger function;
-- the existing trg_sync_order_stock trigger remains attached.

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
