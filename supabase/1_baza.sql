-- Karmienie psa: baza danych z kontami domowników.
-- Wklej całość w Supabase: SQL Editor -> New query -> Run.
-- UWAGA: na początku usuwa poprzednią wersję tabel tej apki (razem z ich danymi).
-- Uruchom to na nowym projekcie albo gdy nie masz jeszcze ważnych danych.

drop table if exists subs, days, house_members, houses cascade;
drop function if exists ensure_house(text), get_state(text, date), save_settings(text, jsonb), save_pantry(text, jsonb),
  add_feeding(text, date, text, jsonb), patch_feeding(text, date, text, jsonb), set_away(text, date, text, text),
  save_sub(text, text, text, jsonb), delete_sub(text, text);

create table houses (
  id          uuid primary key default gen_random_uuid(),
  invite_code text not null unique,
  settings    jsonb,
  pantry      jsonb,
  created_at  timestamptz not null default now()
);

-- Kto (konto) jest którym domownikiem (member_id z ustawień) w którym domu.
create table house_members (
  user_id   uuid primary key references auth.users(id) on delete cascade,
  house_id  uuid not null references houses(id) on delete cascade,
  member_id text not null,
  unique (house_id, member_id)
);

create table days (
  house_id uuid not null references houses(id) on delete cascade,
  day      date not null,
  feedings jsonb not null default '{}'::jsonb,
  away     jsonb not null default '{}'::jsonb,
  reminded jsonb not null default '{}'::jsonb,
  primary key (house_id, day)
);

create table subs (
  endpoint   text primary key,
  house_id   uuid not null references houses(id) on delete cascade,
  user_id    uuid not null references auth.users(id) on delete cascade,
  member_id  text,
  sub        jsonb not null,
  created_at timestamptz not null default now()
);

-- Tabele nie są dostępne bezpośrednio; tylko przez funkcje niżej,
-- które działają wyłącznie dla zalogowanego domownika i jego domu.
alter table houses        enable row level security;
alter table house_members enable row level security;
alter table days          enable row level security;
alter table subs          enable row level security;

create or replace function my_house() returns uuid
language sql stable security definer set search_path = public as $$
  select house_id from house_members where user_id = auth.uid()
$$;

create or replace function my_member() returns text
language sql stable security definer set search_path = public as $$
  select member_id from house_members where user_id = auth.uid()
$$;

create or replace function need_house() returns uuid
language plpgsql stable security definer set search_path = public as $$
declare h uuid := my_house();
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if h is null then raise exception 'no house'; end if;
  return h;
end $$;

create or replace function new_code() returns text
language sql volatile as $$ select replace(gen_random_uuid()::text, '-', '') $$;

create or replace function get_state(p_since date)
returns jsonb language plpgsql security definer set search_path = public as $$
declare h uuid := my_house();
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if h is null then return jsonb_build_object('house', null); end if;
  return (
    select jsonb_build_object(
      'house', x.id,
      'me', my_member(),
      'invite_code', x.invite_code,
      'claimed', coalesce((select jsonb_agg(member_id) from house_members where house_id = x.id), '[]'::jsonb),
      'settings', x.settings,
      'pantry', x.pantry,
      'days', coalesce((
        select jsonb_agg(jsonb_build_object('date', d.day, 'feedings', d.feedings, 'away', d.away) order by d.day desc)
        from days d where d.house_id = x.id and d.day >= p_since
      ), '[]'::jsonb))
    from houses x where x.id = h);
end $$;

create or replace function create_house(p_name text, p_tz text) returns void
language plpgsql security definer set search_path = public as $$
declare h uuid; mid text := 'm' || substr(new_code(), 1, 10);
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  delete from house_members where user_id = auth.uid();
  insert into houses(invite_code, settings) values (new_code(), jsonb_build_object(
    'dog', 'Pies', 'warn', 7, 'remind', 60, 'tz', coalesce(nullif(p_tz, ''), 'Europe/Warsaw'),
    'members', jsonb_build_array(jsonb_build_object('id', mid, 'name', coalesce(nullif(trim(p_name), ''), 'Ja'), 'color', '#e04a2f')),
    'meals', jsonb_build_array(
      jsonb_build_object('id', 'k1', 'name', 'Śniadanie', 'time', '08:00', 'grams', 150),
      jsonb_build_object('id', 'k2', 'name', 'Kolacja',   'time', '18:00', 'grams', 150))
  )) returning id into h;
  insert into house_members(user_id, house_id, member_id) values (auth.uid(), h, mid);
end $$;

-- Podgląd zaproszenia: imię psa i domownicy, którzy nie mają jeszcze konta.
create or replace function invite_info(p_code text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare x houses;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select * into x from houses where invite_code = p_code;
  if x.id is null then return null; end if;
  return jsonb_build_object(
    'dog', x.settings ->> 'dog',
    'free', coalesce((
      select jsonb_agg(jsonb_build_object('id', m ->> 'id', 'name', m ->> 'name'))
      from jsonb_array_elements(coalesce(x.settings -> 'members', '[]'::jsonb)) m
      where not exists (select 1 from house_members hm where hm.house_id = x.id and hm.member_id = m ->> 'id')
    ), '[]'::jsonb));
end $$;

create or replace function join_house(p_code text, p_member text, p_name text) returns void
language plpgsql security definer set search_path = public as $$
declare x houses; mid text; colors text[] := array['#e04a2f','#2f6fe0','#0f8f80','#a24fc2','#b8860b','#5e6c7b']; n int;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select * into x from houses where invite_code = p_code for update;
  if x.id is null then raise exception 'bad code'; end if;
  delete from house_members where user_id = auth.uid();
  if p_member is not null
     and exists (select 1 from jsonb_array_elements(coalesce(x.settings -> 'members', '[]'::jsonb)) m where m ->> 'id' = p_member)
     and not exists (select 1 from house_members where house_id = x.id and member_id = p_member) then
    mid := p_member;
  else
    mid := 'm' || substr(new_code(), 1, 10);
    n := jsonb_array_length(coalesce(x.settings -> 'members', '[]'::jsonb));
    update houses set settings = jsonb_set(coalesce(settings, '{}'::jsonb), '{members}',
      coalesce(settings -> 'members', '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
        'id', mid, 'name', coalesce(nullif(trim(p_name), ''), 'Osoba ' || (n + 1)), 'color', colors[(n % 6) + 1])))
    where id = x.id;
  end if;
  insert into house_members(user_id, house_id, member_id) values (auth.uid(), x.id, mid);
end $$;

create or replace function save_settings(p_settings jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin update houses set settings = p_settings where id = need_house(); end $$;

create or replace function save_pantry(p_pantry jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin update houses set pantry = p_pantry where id = need_house(); end $$;

create or replace function add_feeding(p_day date, p_id text, p_entry jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare h uuid := need_house();
begin
  insert into days(house_id, day, feedings) values (h, p_day, jsonb_build_object(p_id, p_entry))
  on conflict (house_id, day) do update set feedings = days.feedings || jsonb_build_object(p_id, p_entry);
end $$;

create or replace function patch_feeding(p_day date, p_id text, p_patch jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  update days set feedings = jsonb_set(feedings, array[p_id], coalesce(feedings -> p_id, '{}'::jsonb) || p_patch)
   where house_id = need_house() and day = p_day;
end $$;

create or replace function set_away(p_day date, p_meal text) returns void
language plpgsql security definer set search_path = public as $$
declare h uuid := need_house(); v jsonb := jsonb_build_object(my_member(), (extract(epoch from now()) * 1000)::bigint);
begin
  insert into days(house_id, day, away) values (h, p_day, jsonb_build_object(p_meal, v))
  on conflict (house_id, day) do update
    set away = days.away || jsonb_build_object(p_meal, coalesce(days.away -> p_meal, '{}'::jsonb) || v);
end $$;

create or replace function save_sub(p_endpoint text, p_sub jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare h uuid := need_house();
begin
  insert into subs(endpoint, house_id, user_id, member_id, sub) values (p_endpoint, h, auth.uid(), my_member(), p_sub)
  on conflict (endpoint) do update set house_id = excluded.house_id, user_id = excluded.user_id,
    member_id = excluded.member_id, sub = excluded.sub;
end $$;

create or replace function delete_sub(p_endpoint text) returns void
language plpgsql security definer set search_path = public as $$
begin delete from subs where endpoint = p_endpoint and user_id = auth.uid(); end $$;

-- Uprawnienia: tylko zalogowani, i tylko te funkcje.
revoke execute on all functions in schema public from public, anon;
grant execute on function get_state(date), create_house(text, text), invite_info(text), join_house(text, text, text),
  save_settings(jsonb), save_pantry(jsonb), add_feeding(date, text, jsonb), patch_feeding(date, text, jsonb),
  set_away(date, text), save_sub(text, jsonb), delete_sub(text) to authenticated;
