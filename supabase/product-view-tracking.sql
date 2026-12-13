-- فرشته‌لند: شمارنده بازدید جداگانه برای هر محصول
-- این فایل را یک‌بار در Supabase > SQL Editor اجرا کن.

create table if not exists public.product_view_counts (
  product_id uuid primary key references public.products(id) on delete cascade,
  view_count bigint not null default 0 check (view_count >= 0),
  updated_at timestamptz not null default now()
);

alter table public.product_view_counts enable row level security;
revoke all on table public.product_view_counts from public, anon, authenticated;

-- این تابع فقط تعداد بازدید محصول فعال را افزایش می‌دهد و هیچ شناسه کاربری ذخیره نمی‌کند.
create or replace function public.increment_product_view(p_product_id uuid)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  if p_product_id is null then
    return;
  end if;

  insert into public.product_view_counts (product_id, view_count, updated_at)
  select p.id, 1, now()
  from public.products as p
  where p.id = p_product_id
    and p.is_active = true
  on conflict (product_id)
  do update set
    view_count = public.product_view_counts.view_count + 1,
    updated_at = now();
end;
$$;

-- فقط مدیر واردشده می‌تواند آمار محصولات را ببیند.
create or replace function public.get_admin_product_view_stats()
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_stats jsonb;
begin
  if auth.uid() is null or not public.is_admin() then
    raise exception 'Admin access required';
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'product_id', p.id,
        'view_count', coalesce(v.view_count, 0)
      )
    ),
    '[]'::jsonb
  )
  into v_stats
  from public.products as p
  left join public.product_view_counts as v on v.product_id = p.id;

  return v_stats;
end;
$$;

revoke all on function public.increment_product_view(uuid) from public;
revoke all on function public.get_admin_product_view_stats() from public;
revoke all on function public.get_admin_product_view_stats() from anon;
grant execute on function public.increment_product_view(uuid) to anon, authenticated;
grant execute on function public.get_admin_product_view_stats() to authenticated;
