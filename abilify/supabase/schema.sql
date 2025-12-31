-- Supabase schema for Abilify Phase 1

-- Profiles: role based access
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  avatar_url text,
  role text not null check (role in ('therapist','parent')) default 'parent',
  created_at timestamp with time zone default now()
);

alter table public.profiles enable row level security;
drop policy if exists profiles_self_select on public.profiles;
create policy profiles_self_select on public.profiles
  for select using (auth.uid() = id);

-- Auto-create profile on signup
create or replace function public.handle_new_user()
returns trigger as $$
begin
  insert into public.profiles (id)
  values (new.id)
  on conflict (id) do nothing;
  return new;
end;
$$ language plpgsql security definer;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Therapists directory
create table if not exists public.therapists (
  id uuid primary key references public.profiles(id) on delete cascade,
  name text not null,
  city text,
  languages text[] default '{}',
  availability text check (availability in ('online','in_person','both')) default 'both',
  experience_years int default 0,
  rating numeric default 0,
  bio text,
  price_per_session int default 0,
  created_at timestamp with time zone default now()
);

alter table public.therapists enable row level security;
-- Public read access for directory listing
DROP POLICY IF EXISTS therapists_read_public ON public.therapists;
create policy therapists_read_public on public.therapists
  for select using (true);

-- Parents can be linked to children later; keeping simple

-- Sessions
create table if not exists public.sessions (
  id uuid primary key default gen_random_uuid(),
  therapist_id uuid references public.therapists(id) on delete cascade,
  client_name text not null,
  child_age int,
  diagnosis text,
  mode text check (mode in ('video','in_person')) default 'video',
  start_time timestamp with time zone not null,
  status text check (status in ('booked','completed','cancelled')) default 'booked'
);

-- Notes
create table if not exists public.session_notes (
  id uuid primary key default gen_random_uuid(),
  session_id uuid references public.sessions(id) on delete cascade,
  therapist_id uuid references public.therapists(id) on delete cascade,
  summary text,
  observations text,
  activities text,
  recommendations text,
  share_with_parent boolean default true,
  created_at timestamp with time zone default now()
);

-- Activities assigned
create table if not exists public.activities (
  id uuid primary key default gen_random_uuid(),
  therapist_id uuid references public.therapists(id) on delete cascade,
  child_name text,
  category text,
  description text,
  due_date date,
  created_at timestamp with time zone default now()
);

-- Earnings and payouts (basic)
create table if not exists public.transactions (
  id uuid primary key default gen_random_uuid(),
  therapist_id uuid references public.therapists(id) on delete cascade,
  client_name text,
  amount int,
  occurred_at timestamp with time zone default now()
);

-- Reviews
create table if not exists public.reviews (
  id uuid primary key default gen_random_uuid(),
  therapist_id uuid references public.therapists(id) on delete cascade,
  rating int check (rating between 1 and 5),
  comment text,
  tags text[] default '{}',
  created_at timestamp with time zone default now()
);

-- Packages (admin-managed)
create table if not exists public.packages (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  sessions_per_month int not null,
  price int not null,
  is_active boolean default true,
  created_at timestamp with time zone default now()
);
