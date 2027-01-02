create table public.profiles (
  id uuid primary key references auth.users on delete cascade,
  email text,
  role text not null default 'pending' check (role in ('pending','staff','admin'))
);
create table public.academy (
  id int primary key check (id = 1),
  data jsonb not null default '{}',
  version int not null default 0
);
insert into public.academy (id) values (1);

create function public.my_role() returns text
language sql stable security definer set search_path = '' as
$$ select role from public.profiles where id = auth.uid() $$;

create function public.new_user() returns trigger
language plpgsql security definer set search_path = '' as
$$ begin
  insert into public.profiles (id, email) values (new.id, new.email);
  return new;
end $$;
create trigger on_signup after insert on auth.users
for each row execute function public.new_user();

alter table public.profiles enable row level security;
alter table public.academy enable row level security;
grant select, update on public.profiles, public.academy to authenticated;

create policy "read profile" on public.profiles for select to authenticated
  using (id = auth.uid() or public.my_role() = 'admin');
create policy "admin sets role" on public.profiles for update to authenticated
  using (public.my_role() = 'admin' and id <> auth.uid())
  with check (public.my_role() = 'admin');
create policy "staff read" on public.academy for select to authenticated
  using (public.my_role() in ('staff','admin'));
create policy "staff write" on public.academy for update to authenticated
  using (public.my_role() in ('staff','admin'))
  with check (public.my_role() in ('staff','admin'));

-- App mein signup karne ke BAAD, apni email likh kar sirf ye line chalayein:
-- update public.profiles set role = 'admin' where email = 'apni@email.com';
