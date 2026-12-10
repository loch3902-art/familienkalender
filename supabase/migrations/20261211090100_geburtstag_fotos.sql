-- =====================================================================
-- Geburtstage: Profilbilder
--
-- Neu: privater Storage-Bucket "birthday-photos" (max. 200 KB, nur JPEG;
--      die App verkleinert jedes Bild vorher auf 256 x 256 px)
--      + vier Policies auf storage.objects nur für diesen Bucket.
-- Pfad: <family_id>/<birthday_id>-<zeitstempel>.jpg
-- Zugriff nur, wenn der erste Ordner eine eigene Familie ist (my_family_ids).
--
-- Unverändert: alle public-Tabellen, Policies, Rechte, Cron-Jobs.
-- Rückfall: supabase/rollback/20261211090100_geburtstag_fotos.rollback.sql
-- =====================================================================
begin;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('birthday-photos', 'birthday-photos', false, 204800, array['image/jpeg'])
on conflict (id) do nothing;

create policy "Family members read birthday photos" on storage.objects
  as permissive for select to authenticated
  using (bucket_id = 'birthday-photos'
         and (storage.foldername(name))[1] in (select f::text from public.my_family_ids() f));

create policy "Family members upload birthday photos" on storage.objects
  as permissive for insert to authenticated
  with check (bucket_id = 'birthday-photos'
              and (storage.foldername(name))[1] in (select f::text from public.my_family_ids() f));

create policy "Family members update birthday photos" on storage.objects
  as permissive for update to authenticated
  using      (bucket_id = 'birthday-photos'
              and (storage.foldername(name))[1] in (select f::text from public.my_family_ids() f))
  with check (bucket_id = 'birthday-photos'
              and (storage.foldername(name))[1] in (select f::text from public.my_family_ids() f));

create policy "Family members delete birthday photos" on storage.objects
  as permissive for delete to authenticated
  using (bucket_id = 'birthday-photos'
         and (storage.foldername(name))[1] in (select f::text from public.my_family_ids() f));

commit;
