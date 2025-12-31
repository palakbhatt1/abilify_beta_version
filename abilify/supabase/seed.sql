insert into public.profiles (id, full_name, role) values
  ('00000000-0000-0000-0000-000000000001','Joya Saini','therapist') on conflict do nothing;

insert into public.therapists (id, name, city, languages, availability, experience_years, rating, bio, price_per_session)
values
  ('00000000-0000-0000-0000-000000000001','Joya Saini','Delhi', ARRAY['English','Hindi'], 'both', 5, 4.9, 'Child psychologist and speech therapist', 1200)
  on conflict (id) do nothing;
