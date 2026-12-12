-- Fereshte Land: optional short product videos
-- Run once in Supabase SQL Editor before using the video fields in the admin panel.

create table if not exists public.product_videos (
  product_id uuid primary key references public.products(id) on delete cascade,
  storage_path text not null unique,
  created_at timestamptz not null default now()
);

alter table public.product_videos enable row level security;

drop policy if exists "Admins manage product videos" on public.product_videos;
create policy "Admins manage product videos"
on public.product_videos for all to authenticated
using (public.is_admin())
with check (public.is_admin());

drop policy if exists "Anyone can view active product videos" on public.product_videos;
create policy "Anyone can view active product videos"
on public.product_videos for select to anon, authenticated
using (exists (select 1 from public.products p where p.id = product_videos.product_id and p.is_active = true));

grant select on public.product_videos to anon, authenticated;
grant insert, update, delete on public.product_videos to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('product-videos', 'product-videos', true, 26214400, array['video/mp4','video/webm'])
on conflict (id) do update set public=excluded.public, file_size_limit=excluded.file_size_limit, allowed_mime_types=excluded.allowed_mime_types;

drop policy if exists "Admins upload product videos" on storage.objects;
create policy "Admins upload product videos" on storage.objects for insert to authenticated
with check (bucket_id='product-videos' and public.is_admin());

drop policy if exists "Admins update product videos" on storage.objects;
create policy "Admins update product videos" on storage.objects for update to authenticated
using (bucket_id='product-videos' and public.is_admin())
with check (bucket_id='product-videos' and public.is_admin());

drop policy if exists "Admins delete product videos" on storage.objects;
create policy "Admins delete product videos" on storage.objects for delete to authenticated
using (bucket_id='product-videos' and public.is_admin());
