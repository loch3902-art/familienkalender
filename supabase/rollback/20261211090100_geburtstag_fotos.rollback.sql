-- Rückfall zu 20261211090100_geburtstag_fotos.sql
-- Entfernt die Zugriffsregeln: danach kann niemand mehr Profilbilder lesen
-- oder hochladen. Der (private) Bucket selbst bleibt bestehen, weil Supabase
-- das Löschen von Dateien per SQL nicht erlaubt. Wer ihn ganz entfernen will:
-- Dashboard -> Storage -> birthday-photos -> leeren und löschen.
-- Danach in der App photo_path leeren:
--   update public.birthdays set photo_path = null where photo_path is not null;
begin;
drop policy if exists "Family members read birthday photos"   on storage.objects;
drop policy if exists "Family members upload birthday photos" on storage.objects;
drop policy if exists "Family members update birthday photos" on storage.objects;
drop policy if exists "Family members delete birthday photos" on storage.objects;
commit;
