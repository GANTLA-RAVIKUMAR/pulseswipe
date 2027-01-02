-- Profile pictures: one of the app's drawn avatars ('a1' to 'a12') or a photo
-- the reader uploaded to their own folder.
alter table public.profiles add column avatar text;

alter table public.profiles add constraint profiles_avatar_known check (
  avatar is null
  or avatar ~ '^a([1-9]|1[0-2])$'
  or (
    auth_uid is not null
    and char_length(avatar) <= 250
    and starts_with(
      avatar,
      'https://tabbqnjagvddphmlvmut.supabase.co/storage/v1/object/public/avatars/' || auth_uid::text || '/'
    )
  )
);

-- New accounts start with a random avatar; the sample reporters keep initials.
update public.profiles
  set avatar = 'a' || (1 + floor(random() * 12))::int
  where auth_uid is not null;
alter table public.profiles
  alter column avatar set default 'a' || (1 + floor(random() * 12))::int;

-- The app sends a 256 px square PNG, drawn anew, so without camera data.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 307200, array['image/png'])
on conflict (id) do nothing;

create policy "avatars: own upload"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

-- Needed to find and remove the previous photo.
create policy "avatars: own list"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

create policy "avatars: own delete"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
