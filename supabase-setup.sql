-- ============================================================
-- إعداد قاعدة بيانات تطبيق «حفظ جزء عمّ» على Supabase
-- الصق هذا الملف كله في: SQL Editor ← New query ← Run
-- يمكن تشغيله أكثر من مرة دون ضرر.
-- ============================================================

-- ١) عدّاد الزيارات اليومية (بلا أي بيانات شخصية)
create table if not exists public.visits (
  day date primary key,
  n   bigint not null default 0
);
alter table public.visits enable row level security;
-- لا توجد سياسة قراءة عامة: الأرقام تراها أنت فقط من لوحة Supabase.

create or replace function public.hit() returns void
language sql security definer set search_path = public as $$
  insert into visits(day, n) values (current_date, 1)
  on conflict (day) do update set n = visits.n + 1;
$$;
revoke all on function public.hit() from public;
grant execute on function public.hit() to anon, authenticated;

-- ٢) المستخدمون: صف واحد لكل جهاز (حساب مجهول، باسم مستعار فقط)
create table if not exists public.players (
  id         uuid primary key default auth.uid() references auth.users on delete cascade,
  name       text not null check (char_length(name) between 1 and 30),
  pts        int  not null default 0 check (pts >= 0),
  streak     int  not null default 0 check (streak >= 0),
  days       int  not null default 0 check (days >= 0),
  mastered   int  not null default 0 check (mastered between 0 and 564),
  updated_at timestamptz not null default now()
);
alter table public.players enable row level security;
drop policy if exists "players read"       on public.players;
drop policy if exists "players insert own" on public.players;
drop policy if exists "players update own" on public.players;
create policy "players read"       on public.players for select using (true);
create policy "players insert own" on public.players for insert with check (id = auth.uid());
create policy "players update own" on public.players for update using (id = auth.uid()) with check (id = auth.uid());

-- ٣) التحدّيات
create table if not exists public.challenges (
  code       text primary key check (code ~ '^C[0-9]{2,3}-[0-9]{2,3}-[0-9A-Z]{4,6}$'),
  owner      uuid not null default auth.uid() references auth.users on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.challenges enable row level security;
drop policy if exists "challenges read"       on public.challenges;
drop policy if exists "challenges create"     on public.challenges;
drop policy if exists "challenges delete own" on public.challenges;
create policy "challenges read"       on public.challenges for select using (true);
create policy "challenges create"     on public.challenges for insert with check (owner = auth.uid());
create policy "challenges delete own" on public.challenges for delete using (owner = auth.uid());

-- ٤) تقدّم كل مشارك في كل تحدٍّ
create table if not exists public.challenge_progress (
  code       text not null references public.challenges on delete cascade,
  player     uuid not null default auth.uid() references auth.users on delete cascade,
  name       text not null check (char_length(name) between 1 and 30),
  m          int  not null default 0 check (m >= 0),
  tot        int  not null check (tot between 1 and 564),
  sd         int  not null default 0 check (sd >= 0),
  pts        int  not null default 0 check (pts >= 0),
  done_at    timestamptz,
  joined_at  timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (code, player)
);
create index if not exists challenge_progress_code on public.challenge_progress(code);
alter table public.challenge_progress enable row level security;
drop policy if exists "progress read"       on public.challenge_progress;
drop policy if exists "progress insert own" on public.challenge_progress;
drop policy if exists "progress update own" on public.challenge_progress;
drop policy if exists "progress delete"     on public.challenge_progress;
create policy "progress read"       on public.challenge_progress for select using (true);
create policy "progress insert own" on public.challenge_progress for insert with check (player = auth.uid());
create policy "progress update own" on public.challenge_progress for update using (player = auth.uid()) with check (player = auth.uid());
-- يحذف المشارك نفسه، أو يحذفه منشئ التحدي (للإشراف)
create policy "progress delete" on public.challenge_progress for delete using (
  player = auth.uid()
  or exists (select 1 from public.challenges c where c.code = challenge_progress.code and c.owner = auth.uid())
);

-- تحديث الترتيب مباشرة أمام المشاركين
do $$ begin
  alter publication supabase_realtime add table public.challenge_progress;
exception when others then null; end $$;

-- ٥) السماح للمستخدم بحذف نفسه من لوحة الشرف
drop policy if exists "players delete own" on public.players;
create policy "players delete own" on public.players for delete using (id = auth.uid());

-- ٦) صلاحيات الوصول للجداول (المشاريع الجديدة لا تمنحها تلقائياً)
-- قواعد الحماية (RLS) أعلاه تبقى مطبّقة فوق هذه الصلاحيات.
grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on public.challenge_progress to authenticated;
grant select, insert, delete on public.challenges to authenticated;
grant select, insert, update, delete on public.players to authenticated;
grant select on public.challenge_progress, public.challenges, public.players to anon;

-- ٧) عدّادات استخدام مجهولة (أرقام يومية مجمّعة فقط، بلا أي معرّف)
create table if not exists public.stats (
  day  date not null,
  kind text not null,
  n    bigint not null default 0,
  primary key (day, kind)
);
alter table public.stats enable row level security;
create or replace function public.bump(k text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if k not in ('new','install','start','active','lesson','surah','juz','d7') then return; end if;
  insert into stats(day, kind, n) values (current_date, k, 1)
  on conflict (day, kind) do update set n = stats.n + 1;
end $$;
revoke all on function public.bump(text) from public;
grant execute on function public.bump(text) to anon, authenticated;
