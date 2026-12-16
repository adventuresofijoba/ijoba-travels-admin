-- Remember old slugs so renamed packages/destinations/stories keep working.
-- The website looks up an unknown slug here and 301-redirects to the item's
-- current slug. Rows are added automatically whenever a slug is changed.
-- Safe to run more than once.

create table if not exists slug_redirects (
  entity     text not null check (entity in ('packages', 'destinations', 'stories')),
  old_slug   text not null,
  target_id  uuid not null,
  created_at timestamptz not null default now(),
  primary key (entity, old_slug)
);

alter table slug_redirects enable row level security;

drop policy if exists "Slug redirects are viewable by everyone" on slug_redirects;
create policy "Slug redirects are viewable by everyone"
  on slug_redirects for select
  using (true);

-- Record the previous slug whenever a slug changes.
create or replace function record_slug_redirect()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.slug is distinct from old.slug then
    -- The new slug is live again, so it must not redirect anywhere.
    delete from slug_redirects
     where entity = tg_table_name and old_slug = new.slug;

    if old.slug is not null and old.slug <> '' then
      insert into slug_redirects (entity, old_slug, target_id)
      values (tg_table_name, old.slug, new.id)
      on conflict (entity, old_slug) do update set target_id = excluded.target_id;
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists packages_slug_redirect on packages;
create trigger packages_slug_redirect
  after update of slug on packages
  for each row execute function record_slug_redirect();

drop trigger if exists destinations_slug_redirect on destinations;
create trigger destinations_slug_redirect
  after update of slug on destinations
  for each row execute function record_slug_redirect();

drop trigger if exists stories_slug_redirect on stories;
create trigger stories_slug_redirect
  after update of slug on stories
  for each row execute function record_slug_redirect();

-- Package slugs that were live (and in the sitemap) before the Dec 2026
-- renames, mapped to each package's current slug.
insert into slug_redirects (entity, old_slug, target_id)
select 'packages', m.old_slug, p.id
from (values
  ('oceanfront odyssey',                          'maldives-holiday-package'),
  ('oceanfront-odyssey',                          'maldives-holiday-package'),
  ('kigali-africa-s-hidden-gem',                  'kigali-rwanda-holiday-package'),
  ('untouched-unhurried-unforgettable',           'seychelles-holiday-vacation-from-nigeria'),
  ('the-red-city-will-steal-your-heart',          'marrakech-morocco-holiday-package'),
  ('go-big-or-go-home',                           'dubai-uae-holiday-package'),
  ('where-two-continents-collide',                'istanbul-turkey-holiday-package'),
  ('the-hakuna-matata-experience',                'nairobi-kenya-holiday-package'),
  ('where-mountains-meet-the-ocean',              'cape-town-south-africa-holiday-package'),
  ('discover-doha',                               'discover-doha-from-nigeria'),
  ('classic-chaotic-completely-worth-it',         'london-uk-holiday-package'),
  ('explore-zanzibar',                            'zanzibar-tanzania-holiday-package'),
  ('singapore-bali-two-worlds-one-epic-trip',     'singapore-bali-holiday-package'),
  ('the-west-africa-road-trip-accra-lom-cotonou', 'west-africa-road-trip-accra-lome-cotonou')
) as m(old_slug, new_slug)
join packages p on p.slug = m.new_slug
on conflict (entity, old_slug) do update set target_id = excluded.target_id;
