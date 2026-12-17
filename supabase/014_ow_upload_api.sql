-- =============================================================================
-- DashMaxx migration 014: Overwatch upload API for the stats reader
--   * ow_match_stats: assists + role
--   * ow_matches.map is optional (the stats reader can't read the map yet)
--   * ow_upload_tokens: hashed upload tokens, not readable through the API
--   * upload_ow_match(token, match): one call stores a match + its stats,
--     callable with the anon key, checks the token, all or nothing
--   * set_ow_match_map(match_id, map): any signed-in user can fill in the map
--     (and with it the mode) of any match, nothing else
-- Paste into Supabase → SQL Editor → Run. Safe to re-run.
-- Making the upload token is a separate snippet at the bottom of this file.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- New stats + optional map
-- -----------------------------------------------------------------------------
alter table public.ow_match_stats add column if not exists assists integer check (assists >= 0);
alter table public.ow_match_stats add column if not exists role text check (role in ('tank', 'damage', 'support'));

alter table public.ow_matches alter column map drop not null;


-- -----------------------------------------------------------------------------
-- Map → mode, same table as MAP_MODES in src/lib/overwatch.js (keep in sync).
-- Case-insensitive, null for an unknown or empty map.
-- -----------------------------------------------------------------------------
create or replace function public.ow_mode_for_map(p_map text)
returns text
language sql
immutable
set search_path = ''
as $$
  select m.mode
  from (values
    ('Antarctic Peninsula', 'control'), ('Busan', 'control'), ('Ilios', 'control'),
    ('Lijiang Tower', 'control'), ('Nepal', 'control'), ('Oasis', 'control'), ('Samoa', 'control'),
    ('Circuit Royal', 'escort'), ('Dorado', 'escort'), ('Havana', 'escort'), ('Junkertown', 'escort'),
    ('Rialto', 'escort'), ('Route 66', 'escort'), ('Shambali Monastery', 'escort'),
    ('Watchpoint: Gibraltar', 'escort'),
    ('Blizzard World', 'hybrid'), ('Eichenwalde', 'hybrid'), ('Hollywood', 'hybrid'),
    ('King''s Row', 'hybrid'), ('Midtown', 'hybrid'), ('Numbani', 'hybrid'), ('Paraíso', 'hybrid'),
    ('Colosseo', 'push'), ('Esperança', 'push'), ('New Queen Street', 'push'), ('Runasapi', 'push'),
    ('New Junk City', 'flashpoint'), ('Suravasa', 'flashpoint'), ('Aatlis', 'flashpoint'),
    ('Hanaoka', 'clash'), ('Throne of Anubis', 'clash')
  ) as m (map, mode)
  where lower(m.map) = lower(trim(p_map));
$$;

revoke all on function public.ow_mode_for_map(text) from public, anon, authenticated;


-- -----------------------------------------------------------------------------
-- Upload tokens. Only the sha256 hash is stored. RLS on and no policies or
-- grants, so neither the anon key nor a signed-in user can read this table.
-- profile_id = the profile uploaded matches are logged under (created_by).
-- -----------------------------------------------------------------------------
create table if not exists public.ow_upload_tokens (
  id           bigint generated always as identity primary key,
  token_hash   text not null unique,
  profile_id   uuid not null references public.profiles (id) on delete cascade,
  label        text,
  created_at   timestamptz not null default now(),
  last_used_at timestamptz,
  revoked_at   timestamptz
);

alter table public.ow_upload_tokens enable row level security;
revoke all on public.ow_upload_tokens from anon, authenticated;


-- -----------------------------------------------------------------------------
-- upload_ow_match: called by the stats reader with the anon key.
--
-- p_match:
--   {"map": "Busan" | null, "result": "win" | "loss",
--    "queue": "competitive" | "quickplay", "season": "Season 5" | null,
--    "players": [{"name": "<DashMaxx username>", "hero": "Zarya",
--                 "role": "tank" | "damage" | "support" | null,
--                 "eliminations": 12, "assists": 3, "deaths": 4,
--                 "damage": 8123, "healing": 0, "mitigation": 9000}, ...]}
--
-- 1 to 5 players. Names that are not a DashMaxx username are skipped and
-- returned in "skipped". Season defaults to the latest season in the data.
-- Returns {"match_id": 123, "skipped": ["..."]}. Any error stores nothing.
-- -----------------------------------------------------------------------------
create or replace function public.upload_ow_match(p_token text, p_match jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_token_id   bigint;
  v_profile_id uuid;
  v_map        text;
  v_season     text;
  v_match_id   bigint;
  v_player     jsonb;
  v_player_id  uuid;
  v_name       text;
  v_names      text[] := '{}';
  v_skipped    text[] := '{}';
  v_field      text;
  v_stat_keys  constant text[] := array['eliminations', 'assists', 'deaths', 'damage', 'healing', 'mitigation'];
begin
  select t.id, t.profile_id into v_token_id, v_profile_id
  from public.ow_upload_tokens t
  where t.token_hash = encode(sha256(convert_to(coalesce(p_token, ''), 'UTF8')), 'hex')
    and t.revoked_at is null;
  if v_token_id is null or coalesce(p_token, '') = '' then
    raise exception 'Invalid upload token' using errcode = '28000';
  end if;

  if p_match is null or jsonb_typeof(p_match) <> 'object' then
    raise exception 'Match must be a JSON object' using errcode = '22023';
  end if;
  if coalesce(p_match ->> 'result', '') not in ('win', 'loss') then
    raise exception 'result must be win or loss' using errcode = '22023';
  end if;
  if coalesce(p_match ->> 'queue', '') not in ('competitive', 'quickplay') then
    raise exception 'queue must be competitive or quickplay' using errcode = '22023';
  end if;
  if coalesce(jsonb_typeof(p_match -> 'map'), 'null') not in ('null', 'string') then
    raise exception 'map must be text or null' using errcode = '22023';
  end if;
  if coalesce(jsonb_typeof(p_match -> 'season'), 'null') not in ('null', 'string') then
    raise exception 'season must be text or null' using errcode = '22023';
  end if;
  if jsonb_typeof(p_match -> 'players') is distinct from 'array'
     or jsonb_array_length(p_match -> 'players') not between 1 and 5 then
    raise exception 'players must be a list of 1 to 5 players' using errcode = '22023';
  end if;

  for v_player in select * from jsonb_array_elements(p_match -> 'players') loop
    if jsonb_typeof(v_player) <> 'object' or coalesce(jsonb_typeof(v_player -> 'name'), '') <> 'string'
       or trim(v_player ->> 'name') = '' then
      raise exception 'Every player needs a name' using errcode = '22023';
    end if;
    v_name := trim(v_player ->> 'name');
    if v_name = any (v_names) then
      raise exception 'Player % is in the match twice', v_name using errcode = '22023';
    end if;
    v_names := v_names || v_name;
    if coalesce(jsonb_typeof(v_player -> 'hero'), 'null') not in ('null', 'string') then
      raise exception 'hero of % must be text or null', v_name using errcode = '22023';
    end if;
    if coalesce(jsonb_typeof(v_player -> 'role'), 'null') <> 'null'
       and coalesce(v_player ->> 'role', '') not in ('tank', 'damage', 'support') then
      raise exception 'role of % must be tank, damage, support or null', v_name using errcode = '22023';
    end if;
    foreach v_field in array v_stat_keys loop
      if coalesce(jsonb_typeof(v_player -> v_field), 'null') = 'null' then
        continue;
      end if;
      if jsonb_typeof(v_player -> v_field) <> 'number' then
        raise exception '% of % must be a number', v_field, v_name using errcode = '22023';
      end if;
      if (v_player ->> v_field)::numeric < 0
         or (v_player ->> v_field)::numeric <> trunc((v_player ->> v_field)::numeric)
         or (v_player ->> v_field)::numeric > 2147483647 then
        raise exception '% of % must be a whole number of 0 or more', v_field, v_name using errcode = '22023';
      end if;
    end loop;
  end loop;

  v_map := nullif(trim(p_match ->> 'map'), '');
  v_season := nullif(trim(p_match ->> 'season'), '');
  if v_season is null then
    select m.season into v_season
    from public.ow_matches m
    where m.season is not null
    order by m.created_at desc
    limit 1;
    v_season := coalesce(v_season, 'Season 5');
  end if;

  insert into public.ow_matches (map, result, mode, season, queue, created_by)
  values (v_map, p_match ->> 'result', public.ow_mode_for_map(v_map), v_season, p_match ->> 'queue', v_profile_id)
  returning id into v_match_id;

  for v_player in select * from jsonb_array_elements(p_match -> 'players') loop
    v_name := trim(v_player ->> 'name');
    select p.id into v_player_id from public.profiles p where p.username = v_name;
    if v_player_id is null then
      v_skipped := v_skipped || v_name;
      continue;
    end if;
    insert into public.ow_match_stats
      (match_id, player_id, hero, role, eliminations, assists, deaths, damage, healing, mitigation)
    values (
      v_match_id, v_player_id,
      nullif(trim(v_player ->> 'hero'), ''),
      v_player ->> 'role',
      (v_player ->> 'eliminations')::integer,
      (v_player ->> 'assists')::integer,
      (v_player ->> 'deaths')::integer,
      (v_player ->> 'damage')::integer,
      (v_player ->> 'healing')::integer,
      (v_player ->> 'mitigation')::integer
    );
  end loop;

  update public.ow_upload_tokens set last_used_at = now() where id = v_token_id;

  return jsonb_build_object('match_id', v_match_id, 'skipped', to_jsonb(v_skipped));
end;
$$;

revoke all on function public.upload_ow_match(text, jsonb) from public, anon, authenticated;
grant execute on function public.upload_ow_match(text, jsonb) to anon, authenticated;


-- -----------------------------------------------------------------------------
-- set_ow_match_map: any signed-in user can set the map of any match.
-- Only map and mode change. An empty map sets both back to null.
-- -----------------------------------------------------------------------------
create or replace function public.set_ow_match_map(p_match_id bigint, p_map text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_map text := nullif(trim(p_map), '');
begin
  if auth.uid() is null then
    raise exception 'Sign in to set the map' using errcode = '28000';
  end if;
  update public.ow_matches
  set map = v_map, mode = public.ow_mode_for_map(v_map)
  where id = p_match_id;
  if not found then
    raise exception 'Match % not found', p_match_id using errcode = '22023';
  end if;
end;
$$;

revoke all on function public.set_ow_match_map(bigint, text) from public, anon, authenticated;
grant execute on function public.set_ow_match_map(bigint, text) to authenticated;


-- =============================================================================
-- Admin only, NOT part of the migration: make the stats reader upload token.
-- Run once in the SQL Editor (select the lines without the leading "-- ").
-- It shows the plain token once. Only its hash is stored, so copy it now.
--
-- with new_token as materialized (
--   select 'dmx_' || replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '') as token
-- ), stored as (
--   insert into public.ow_upload_tokens (token_hash, profile_id, label)
--   select encode(sha256(convert_to(t.token, 'UTF8')), 'hex'), p.id, 'stats_reader'
--   from new_token t, public.profiles p
--   where p.username = 'FlokoTheLoco'
--   returning id
-- )
-- select t.token from new_token t, stored;
--
-- Leaked or lost: revoke it, then make a new one with the snippet above.
--
-- update public.ow_upload_tokens set revoked_at = now() where revoked_at is null;
-- =============================================================================
