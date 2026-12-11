-- Fereshte Land: secure customer order tracking
-- Supports legacy 8-character and newer 12-character order codes.
create or replace function public.track_customer_order(
  p_order_code text,
  p_phone text
)
returns table (
  order_status text,
  order_created_at timestamptz,
  order_total numeric,
  order_items jsonb
)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_code text;
  v_phone text;
  v_count integer;
begin
  v_code := lower(btrim(coalesce(p_order_code, '')));
  v_phone := regexp_replace(
    translate(
      coalesce(p_phone, ''),
      '۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩',
      '01234567890123456789'
    ),
    '[^0-9]',
    '',
    'g'
  );

  if v_code !~ '^(?:[0-9a-f]{8}|[0-9a-f]{12})$'
     or length(v_phone) < 10
     or length(v_phone) > 13 then
    return;
  end if;

  select count(*) into v_count
  from public.orders o
  where left(replace(o.id::text, '-', ''), length(v_code)) = v_code
    and regexp_replace(
      translate(
        coalesce(o.phone, ''),
        '۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩',
        '01234567890123456789'
      ),
      '[^0-9]',
      '',
      'g'
    ) = v_phone;

  if v_count <> 1 then
    return;
  end if;

  return query
  select
    o.status::text,
    o.created_at,
    o.total,
    coalesce(o.items, '[]'::jsonb)
  from public.orders o
  where left(replace(o.id::text, '-', ''), length(v_code)) = v_code
    and regexp_replace(
      translate(
        coalesce(o.phone, ''),
        '۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩',
        '01234567890123456789'
      ),
      '[^0-9]',
      '',
      'g'
    ) = v_phone
  limit 1;
end;
$$;

revoke all on function public.track_customer_order(text, text) from public;
grant execute on function public.track_customer_order(text, text) to anon, authenticated;
