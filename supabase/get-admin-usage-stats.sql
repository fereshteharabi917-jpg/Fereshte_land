-- فرشته‌لند: آمار فضای Storage و پایگاه داده برای پنل مدیر
-- این دستور را فقط یک‌بار در Supabase > SQL Editor اجرا کن.

create or replace function public.get_admin_usage_stats()
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public, storage
as $$
declare
  v_storage_bytes bigint := 0;
  v_storage_objects bigint := 0;
  v_database_bytes bigint := 0;
  v_buckets jsonb := '[]'::jsonb;
begin
  if auth.uid() is null or not public.is_admin() then
    raise exception 'Admin access required';
  end if;

  select
    coalesce(sum(case when (o.metadata->>'size') ~ '^[0-9]+$' then (o.metadata->>'size')::bigint else 0 end), 0),
    count(*)
  into v_storage_bytes, v_storage_objects
  from storage.objects as o;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'name', b.name,
        'bytes', coalesce(x.bytes, 0),
        'objects', coalesce(x.objects, 0)
      ) order by b.name
    ),
    '[]'::jsonb
  )
  into v_buckets
  from storage.buckets as b
  left join (
    select
      bucket_id,
      sum(case when (metadata->>'size') ~ '^[0-9]+$' then (metadata->>'size')::bigint else 0 end) as bytes,
      count(*) as objects
    from storage.objects
    group by bucket_id
  ) as x on x.bucket_id = b.id;

  v_database_bytes := pg_database_size(current_database());

  return jsonb_build_object(
    'storage_bytes', v_storage_bytes,
    'storage_objects', v_storage_objects,
    'storage_by_bucket', v_buckets,
    'database_bytes', v_database_bytes
  );
end;
$$;

revoke all on function public.get_admin_usage_stats() from public;
revoke all on function public.get_admin_usage_stats() from anon;
grant execute on function public.get_admin_usage_stats() to authenticated;
