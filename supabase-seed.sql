-- Run this once in Supabase SQL Editor to copy the current two products
-- and the three Fereshte Land categories into the database.
insert into public.categories (id, name, description, sort_order)
values
('handheld', 'کیف‌های دستی و دوشی', 'مدل‌های خوش‌استایل برای استفاده روزمره.', 1),
('crossbody', 'کیف‌های کراس‌بادی و کوچک', 'مدل‌های جمع‌وجور و کاربردی.', 2),
('tote', 'کیف‌های بزرگ و جادار', 'انتخاب‌هایی برای روزهایی که وسایل بیشتری همراه داری.', 3)
on conflict (id) do update
set name = excluded.name,
    description = excluded.description,
    sort_order = excluded.sort_order;

insert into public.products (id, category_id, name, description, price, is_active)
values
('a1111111-1111-4111-8111-111111111111', 'handheld',
 'مدل Coach طرح دوربینی',
 'کیفی ترند، شیک و جادار؛ مناسب استفاده روزمره و مهمانی‌ها. دارای بند بلند قابل تنظیم و بدنه از چرم مصنوعی، با کیفیت مسترکوالیتی.',
 1599000, true),
('b2222222-2222-4222-8222-222222222222', 'crossbody',
 'کیف صندوقی Miu Miu',
 'کیف دستی شیک با طراحی ترند و مینیمال؛ قابل استفاده به‌صورت دستی و همراه بند بلند اسپرت. تهیه‌شده از چرم مصنوعی با کیفیت مسترکوالیتی.',
 999000, true)
on conflict (id) do update
set category_id = excluded.category_id,
    name = excluded.name,
    description = excluded.description,
    price = excluded.price,
    is_active = excluded.is_active;

insert into public.product_images (product_id, storage_path, alt_text, sort_order)
select 'a1111111-1111-4111-8111-111111111111'::uuid, v.path, 'مدل Coach طرح دوربینی', v.position
from (values
('https://fereshteland.ir/images/handheld/-6584185321230033152_1357824237590155.jpg', 0),
('https://fereshteland.ir/images/handheld/-6721574572993798398_1357862558037542.jpg', 1),
('https://fereshteland.ir/images/handheld/3242395811511017217_1357828155249232.jpg', 2),
('https://fereshteland.ir/images/handheld/4250123128517500672_1357823767179001.jpg', 3)
) as v(path, position)
where not exists (
  select 1 from public.product_images pi
  where pi.product_id = 'a1111111-1111-4111-8111-111111111111'::uuid
    and pi.storage_path = v.path
);

insert into public.product_images (product_id, storage_path, alt_text, sort_order)
select 'b2222222-2222-4222-8222-222222222222'::uuid, v.path, 'کیف صندوقی Miu Miu', v.position
from (values
('https://fereshteland.ir/images/crossbody/6629821968033849088_1358466035408347.jpg', 0),
('https://fereshteland.ir/images/crossbody/8809950260128456448_1357838791904540.jpg', 1)
) as v(path, position)
where not exists (
  select 1 from public.product_images pi
  where pi.product_id = 'b2222222-2222-4222-8222-222222222222'::uuid
    and pi.storage_path = v.path
);
