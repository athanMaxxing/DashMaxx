-- =============================================================================
-- DashMaxx migration 013: Chapter 8 Season 1 ("Fortnite Infinite") sprites (5 Dec 2026)
--
-- 17 sprites / 34 variant slots:
--   * 10 new sprites, each with Normal + Infinite (Infinite earns Sprite Dust in Infinite POIs)
--   *  7 returning Chapter 7 Season 3 sprites, each with Normal + Unvaulted
--     (Water, Ghost, Peeky Peely from 5 Dec; Air, Seven, Aura, Zero Point from 12 Dec)
-- New-sprite rarities are datamined (Fortnite.GG) and may change. Returning-sprite rarities
-- weren't published anywhere we could find, so they're set to 'rare' as a placeholder.
-- Nox's datamined "Out of Time" variant is unconfirmed by Epic and left out.
--
-- The Chapter 7 Mini Season sprites stay in the table, so the Sprite Checklist keeps them
-- as a past season (season picker). Paste into Supabase → SQL Editor → Run. Safe to re-run.
-- =============================================================================

insert into public.fortnite_sprites (name, season, rarity, variants, how_to_get, created_by) values
  ('Stitchup',    'Chapter 8 Season 1', 'rare',      '{Normal,Infinite}',  'Healing items heal more. Wandering, Sprite Chests, chests or supply drops, then extract', null),
  ('Fixem',       'Chapter 8 Season 1', 'rare',      '{Normal,Infinite}',  'Vehicles get more health and burn fuel slower. Find it, then extract', null),
  ('Specks',      'Chapter 8 Season 1', 'rare',      '{Normal,Infinite}',  'Shares Sprite XP with the other sprites you carry. Find it, then extract', null),
  ('Maddival',    'Chapter 8 Season 1', 'epic',      '{Normal,Infinite}',  'Shield Bubble Jr. when your shield breaks. Find it, then extract', null),
  ('Burdie',      'Chapter 8 Season 1', 'epic',      '{Normal,Infinite}',  'Nearby squadmates get part of your healing. Find it, then extract', null),
  ('Durrry',      'Chapter 8 Season 1', 'epic',      '{Normal,Infinite}',  'Containers can hold food, and food heals more. Find it, then extract', null),
  ('Nox',         'Chapter 8 Season 1', 'legendary', '{Normal,Infinite}',  'Shorter cooldowns and recharge times. Find it, then extract', null),
  ('Dirk',        'Chapter 8 Season 1', 'legendary', '{Normal,Infinite}',  'Crouch for a few seconds to cloak. Find it, then extract', null),
  ('Cammo',       'Chapter 8 Season 1', 'legendary', '{Normal,Infinite}',  'Ammo on level up (every elim at max level). Find it, then extract', null),
  ('Fin',         'Chapter 8 Season 1', 'mythic',    '{Normal,Infinite}',  'Max level: carry two Infinite Rarity items as an Infinite. Eliminate Infinites to max it', null),
  ('Water',       'Chapter 8 Season 1', 'rare',      '{Normal,Unvaulted}', 'Returning (Season 3), from 5 Dec. Restores shields while in water', null),
  ('Ghost',       'Chapter 8 Season 1', 'rare',      '{Normal,Unvaulted}', 'Returning (Season 3), from 5 Dec. Cloaks you after reloading', null),
  ('Peeky Peely', 'Chapter 8 Season 1', 'rare',      '{Normal,Unvaulted}', 'Returning (Season 3), from 5 Dec. Marks rare variants/carriers but reveals you', null),
  ('Air',         'Chapter 8 Season 1', 'rare',      '{Normal,Unvaulted}', 'Returning (Season 3), from 12 Dec. Faster sprint and jump, no fall damage', null),
  ('Seven',       'Chapter 8 Season 1', 'rare',      '{Normal,Unvaulted}', 'Returning (Season 3), from 12 Dec. Enemy footsteps visible to your squad', null),
  ('Aura',        'Chapter 8 Season 1', 'rare',      '{Normal,Unvaulted}', 'Returning (Season 3), from 12 Dec. Shock Rock charge after dealing enough damage', null),
  ('Zero Point',  'Chapter 8 Season 1', 'rare',      '{Normal,Unvaulted}', 'Returning (Season 3), from 12 Dec. Shield Bubble Jr. when you self-heal', null)
on conflict (season, name) do update
  set rarity = excluded.rarity, variants = excluded.variants, how_to_get = excluded.how_to_get;
