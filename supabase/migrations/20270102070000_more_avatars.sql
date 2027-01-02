-- Twenty drawn avatars instead of twelve ('a1' to 'a20').
alter table public.profiles drop constraint profiles_avatar_known;
alter table public.profiles add constraint profiles_avatar_known check (
  avatar is null
  or avatar ~ '^a([1-9]|1[0-9]|20)$'
  or (
    auth_uid is not null
    and char_length(avatar) <= 250
    and starts_with(
      avatar,
      'https://tabbqnjagvddphmlvmut.supabase.co/storage/v1/object/public/avatars/' || auth_uid::text || '/'
    )
  )
);
alter table public.profiles
  alter column avatar set default 'a' || (1 + floor(random() * 20))::int;
