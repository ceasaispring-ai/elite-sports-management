-- Elite Sports Management — Supabase schema
-- Run in the Supabase SQL Editor (Dashboard → SQL → New query).

-- ---------- PLAYERS / APPLICANTS ----------
create table if not exists players (
  id          bigint generated always as identity primary key,
  slug        text unique not null,
  name        text not null,
  "group"     text not null,             -- Pitcher | Catcher | Infielder | Two-Way
  position    text,
  country     text,
  flag        text,
  heritage    text,
  born        text,
  birthplace  text,
  tier        text,                      -- Pro | College | International | New
  bats        text,
  bio         text,
  teams       jsonb default '[]'::jsonb,
  stats       jsonb default '[]'::jsonb, -- [{label,value}]  ← baseball stats live here
  image_url   text,
  -- intake fields captured from the form:
  age         text,
  phone       text,
  email       text,
  instagram   text,
  applying_for text,                     -- Representation | Coaching | Both
  message     text,
  status      text default 'pending',    -- moderation ON: applicants start as 'pending' until an admin approves
  owner_id    uuid,                      -- reserved for future athlete logins (Supabase Auth)
  sort_order  int default 0,
  created_at  timestamptz default now()
);

alter table players enable row level security;

-- Public can read only published profiles.
create policy "read approved players" on players for select to anon
  using (status = 'approved');

-- The website form can submit applications, but ONLY as 'pending' (moderation).
create policy "public can apply" on players for insert to anon
  with check (status = 'pending');

-- ---------- EVENTS ----------
create table if not exists events (
  id         bigint generated always as identity primary key,
  title      text not null,
  event_date date,
  location   text,
  status     text default 'upcoming',    -- upcoming | past
  blurb      text,
  image_url  text,
  sort_order int default 0,
  created_at timestamptz default now()
);
alter table events enable row level security;
create policy "read events" on events for select to anon using (true);

-- ---------- TESTIMONIALS ----------
create table if not exists testimonials (
  id         bigint generated always as identity primary key,
  quote      text not null,
  name       text,
  role       text,
  sort_order int default 0,
  created_at timestamptz default now()
);
alter table testimonials enable row level security;
create policy "read testimonials" on testimonials for select to anon using (true);

-- ---------- ADMIN AUTHORIZATION ----------
-- Admins are defined by data (an allow-list), not by hardcoding an email in every
-- policy. The list + helper live in a `private` schema that PostgREST does NOT
-- expose, so the helper is usable inside RLS but is not callable via the public API.
create schema if not exists private;

create table if not exists private.esm_admins (
  email    text primary key,
  added_at timestamptz not null default now()
);
alter table private.esm_admins enable row level security;  -- locked down: no policies, only reachable via the helper / service role

-- Seed admin emails here (add/remove rows to manage who can moderate).
insert into private.esm_admins (email) values
  ('elitesportsmanagement50@gmail.com')
on conflict (email) do nothing;

-- True when the current JWT's email is in the allow-list. SECURITY DEFINER so it
-- can read the locked-down table; empty search_path + qualified names for safety.
create or replace function private.is_esm_admin()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from private.esm_admins a
    where lower(a.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );
$$;
grant usage   on schema   private               to authenticated;
grant execute on function private.is_esm_admin() to authenticated;

-- Admins can read every player (including pending) and update them.
create policy "admin read all players" on players for select to authenticated
  using ( private.is_esm_admin() );
create policy "admin update players" on players for update to authenticated
  using ( private.is_esm_admin() ) with check ( private.is_esm_admin() );

-- ---------- STORAGE (player-photos bucket) ----------
-- Public bucket `player-photos` holds athlete + founder photos. Anyone can read
-- (public bucket); only admins can upload / replace.
create policy "admin upload player photos" on storage.objects for insert to authenticated
  with check ( bucket_id = 'player-photos' and private.is_esm_admin() );
create policy "admin list player photos" on storage.objects for select to authenticated
  using ( bucket_id = 'player-photos' and private.is_esm_admin() );
create policy "admin replace player photos" on storage.objects for update to authenticated
  using ( bucket_id = 'player-photos' and private.is_esm_admin() )
  with check ( bucket_id = 'player-photos' and private.is_esm_admin() );

-- ===== STORAGE BUCKET (public) =====
insert into storage.buckets (id,name,public) values ('player-photos','player-photos',true) on conflict (id) do update set public=true;

-- ===== SEED PLAYERS =====
-- Seed data for Elite Sports Management
-- Run AFTER supabase-schema.sql

insert into players (slug, name, "group", position, country, flag, heritage, born, birthplace, tier, bats, bio, teams, stats, sort_order) values
  ('brayan-hernandez', 'Brayan Hernández', 'Two-Way', 'Two-Way (C / 1B / OF)', 'Dominican Republic', '🇩🇴', null, '2001', 'La Vega, Dominican Republic', 'Pro', 'Left', 'A versatile two-way player out of La Vega known for his offensive power from the left side. Developed in the Baltimore Orioles organization, he can catch, play first base and patrol the outfield.', '["Baltimore Orioles org.", "Delmarva Shorebirds", "Aberdeen IronBirds"]'::jsonb, '[]'::jsonb, 0),
  ('gianni-westphal', 'Gianni Westphal', 'Pitcher', 'Pitcher (RHP)', 'Venezuela', '🇻🇪', '🇩🇪', '2001', 'Caracas, Venezuela', 'International', null, 'A Venezuelan pitcher with German citizenship known for a 90 mph fastball and a deep repertoire of slider, sinker and changeup. Played in the German Bundesliga before signing in Italy''s Serie B.', '["Dortmund Wanderers (GER)", "Livorno Baseball 1948 (ITA · Serie B)"]'::jsonb, '[{"label": "Fastball", "value": "90 mph"}]'::jsonb, 1),
  ('jose-cedeno', 'José Cedeño', 'Catcher', 'Catcher', 'Venezuela', '🇻🇪', null, null, 'Venezuela', 'Pro', null, 'A talented catcher developed in the Cleveland Guardians organization after signing as an international prospect. Recognized for his defense behind the plate and a mature approach at a young age.', '["Cleveland Guardians org.", "Dominican Summer League", "Arizona Complex League"]'::jsonb, '[]'::jsonb, 2),
  ('danyer-sanabria', 'Danyer Sanabria', 'Infielder', 'Infielder', 'Venezuela', '🇻🇪', null, null, 'Venezuela', 'Pro', null, 'A Venezuelan talent who has represented his country at the U23 level. Brings experience from affiliated ball plus winter leagues in Argentina and Venezuela and three seasons in Venezuela''s Liga Mayor.', '["Arizona Diamondbacks org.", "Venezuela U23", "Liga Mayor (VEN)"]'::jsonb, '[]'::jsonb, 3),
  ('francesco-mazzei', 'Francesco Mazzei', 'Two-Way', 'Two-Way', 'Spain', '🇪🇸', null, null, 'Madrid, Spain', 'International', null, 'A Spanish talent from Madrid who has represented Spain at both the U18 and U23 national-team levels. A standout in the Spanish baseball system pursuing the U.S. college route.', '["Spain National Team (U18 / U23)"]'::jsonb, '[]'::jsonb, 4),
  ('anderson-pena', 'Anderson Peña', 'Infielder', 'Infielder', 'Spain', '🇪🇸', null, '2006', 'Spain', 'International', null, 'A Spanish infielder developed at the Regensburg Baseball Academy, known for strong defense and contact hitting. Has represented Spain internationally and is pursuing U.S. college baseball with pro potential.', '["Spain National Team", "Regensburg Baseball Academy"]'::jsonb, '[]'::jsonb, 5),
  ('jesus-delgado', 'Jesús Delgado', 'Pitcher', 'Pitcher (LHP)', 'Venezuela', '🇻🇪', null, '2003', 'Guanare, Venezuela', 'Pro', null, 'A left-handed pitcher signed by the Texas Rangers in 2023 who has shown big projection in the minors. Shined as a 2024 DSL All-Star and continued his development in the Arizona Complex League.', '["Texas Rangers org.", "Arizona Complex League"]'::jsonb, '[{"label": "2024 DSL", "value": "All-Star"}, {"label": "Strikeouts", "value": "83 in 64 IP"}]'::jsonb, 6),
  ('lorenzo-gonzalez', 'Lorenzo González', 'Catcher', 'Catcher', 'Venezuela', '🇻🇪', null, null, 'Venezuela', 'College', null, 'A catcher at Campbellsville University whose game is built on consistent receiving, strong blocking and a quick release. Brings leadership and reliable game-calling behind the plate.', '["Campbellsville University (NAIA)"]'::jsonb, '[]'::jsonb, 7),
  ('jaider-morelos', 'Jaider Morelos', 'Infielder', 'Infielder', 'Colombia', '🇨🇴', null, null, 'Colombia', 'College', null, 'A Colombian collegiate player competing at the NAIA level with Montreat College. Known for defensive consistency, versatility and a strong work ethic against high-level college talent.', '["Montreat College (NAIA)"]'::jsonb, '[]'::jsonb, 8),
  ('bret-bowers', 'Bret Bowers', 'Infielder', 'Infielder', 'United States', '🇺🇸', null, null, 'United States', 'College', null, 'A collegiate player developed within the Campbellsville University program at the NAIA level. A member of the Tigers known for his work ethic and coachability against high-level competition.', '["Campbellsville University (NAIA)"]'::jsonb, '[]'::jsonb, 9),
  ('osiris-german', 'Osiris Germán', 'Pitcher', 'Pitcher (RHP)', 'Dominican Republic', '🇩🇴', null, null, 'Dominican Republic', 'Pro', null, 'A professional Dominican pitcher developed in the Minnesota Twins organization after signing as an international free agent in 2016. Advanced to Double-A and earned MLB Spring Training invites with the Twins.', '["Minnesota Twins org.", "Wichita Wind Surge (AA)", "MLB Spring Training"]'::jsonb, '[]'::jsonb, 10),
  ('adam-moser', 'Adam Moser', 'Infielder', 'Infielder / Utility', 'United States', '🇺🇸', null, null, 'Arizona, USA', 'College', 'Right', 'An Arizona native and former Sunrise Mountain High School standout who went on to play infield at College of the Desert. A versatile utility player with elite hitting and an exciting power-and-defense profile.', '["Sunrise Mountain HS", "College of the Desert"]'::jsonb, '[{"label": "2024 AVG", "value": ".317"}, {"label": "Home Runs", "value": "6"}, {"label": "SLG", "value": ".545"}]'::jsonb, 11),
  ('yerardo-ciofani', 'Yerardo Ciofani', 'Pitcher', 'Pitcher (LHP)', 'Venezuela', '🇻🇪', null, '2006', 'Maracaibo, Venezuela', 'Pro', null, 'A left-handed pitcher born in Maracaibo who signed with the Chicago White Sox in December 2023. Played for the DSL White Sox in 2024, posting a strong rookie campaign.', '["Chicago White Sox org.", "DSL White Sox"]'::jsonb, '[{"label": "2024 Record", "value": "5-1"}, {"label": "Strikeouts", "value": "25"}, {"label": "WHIP", "value": "2.16"}]'::jsonb, 12),
  ('javier-useche', 'José Javier Useche', 'Pitcher', 'Pitcher (RHP)', 'Venezuela', '🇻🇪', '🇵🇹', null, 'Venezuela', 'International', null, 'A young Venezuelan-Portuguese right-hander who has stood out in Italy''s Serie B with Porto Sant''Elpidio. Recognized for discipline, precision and competitive maturity, combining power with control.', '["Porto Sant''Elpidio (ITA · Serie B)"]'::jsonb, '[]'::jsonb, 13),
  ('david-chavez', 'David Chávez', 'Pitcher', 'Pitcher (RHP)', 'Venezuela', '🇻🇪', null, null, 'Venezuela', 'International', null, 'A young right-handed pitcher active on the roster of a Serie A team in Italy. His place at a higher level positions him as a player with real growth potential on the Italian league''s visibility window.', '["Serie A (Italy)"]'::jsonb, '[]'::jsonb, 14),
  ('matteo-colalucci', 'Matteo Colalucci', 'Two-Way', 'Pitcher / Infielder', 'Italy', '🇮🇹', null, '2004', 'Anzio, Italy', 'International', 'Right', 'An Italian pitcher and infielder who has played in Serie A and helped earn promotion to Serie B in 2025. Won a silver medal with Italy''s U15 national team at the European Championship.', '["Serie A / Serie B (Italy)", "Italy U15 National Team"]'::jsonb, '[{"label": "U15 Euros", "value": "🥈 Silver"}]'::jsonb, 15),
  ('anthony-quattrocchi', 'Anthony Quattrocchi', 'Pitcher', 'Pitcher (RHP)', 'United States', '🇺🇸', null, null, 'Surprise, Arizona, USA', 'Pro', null, 'A right-handed pitcher recognized for velocity and precision. Set the school strikeout record at Ottawa University Arizona and earned NCCAA First Team All-American honors before advancing to the pro independent leagues.', '["Ottawa University AZ", "Lake Erie (Frontier)", "Staten Island FerryHawks (Atlantic)", "Idaho Falls Chukars (Pioneer)"]'::jsonb, '[{"label": "College", "value": "7-2, 2.55 ERA"}, {"label": "Strikeouts", "value": "83 (school record)"}, {"label": "2021", "value": "NCCAA 1st Team A-A"}]'::jsonb, 16)
on conflict (slug) do nothing;

-- make all seeded athletes publicly visible
update players set status='approved' where status is distinct from 'approved';

-- ===== NEW SIGNING: Ricardo Staurenghi (approved, featured first) =====
insert into players (slug,name,"group",position,country,flag,heritage,born,birthplace,tier,bats,bio,teams,stats,image_url,status,sort_order) values
('ricardo-staurenghi','Ricardo Staurenghi','Catcher','Catcher / Outfield','Italy','🇮🇹',null,'2006','Italy','International','Right','An Italian catcher — who also plays the outfield — developed through the Italian baseball system with Brescia and the Lions Dolphins. He represented Italy at the U-18 European Championship, helping the national team reach the final, and has continued at the senior level with clubs competing in Serie A, establishing himself as one of the country''s promising young catchers. Signed by Elite Sports Management at the Tenerife Winter Tournament.','["Brescia","Lions Dolphins","Italy U18 National Team","Serie A (Italy)"]'::jsonb,'[{"label":"U-18 Euros","value":"🥈 Finalist"}]'::jsonb,'https://pwmkmcqohwandhlexujw.supabase.co/storage/v1/object/public/player-photos/ricardo-staurenghi.jpg','approved',-1)
on conflict (slug) do update set name=excluded.name,"group"=excluded."group",position=excluded.position,country=excluded.country,flag=excluded.flag,born=excluded.born,birthplace=excluded.birthplace,tier=excluded.tier,bats=excluded.bats,bio=excluded.bio,teams=excluded.teams,stats=excluded.stats,image_url=excluded.image_url,status=excluded.status,sort_order=excluded.sort_order;
