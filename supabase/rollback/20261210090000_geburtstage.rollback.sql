-- Rückfall zur Migration 20261210090000_geburtstage.sql
-- Entfernt NUR die neuen Objekte der Geburtstagsfunktion.
-- Bestehende Tabellen, Policies, Funktionen und Daten bleiben unberührt.
-- ACHTUNG: Eingetragene Geburtstage und das Geburtstags-Versandprotokoll
-- gehen dabei verloren. Vorher bei Bedarf sichern:
--   select * from public.birthdays;
-- Vorher in swift-handler BIRTHDAY_PUSH=off setzen (oder v4 deployen).
begin;

alter publication supabase_realtime drop table public.birthdays;

drop table public.birthday_notifications;
drop table public.birthday_notification_settings;
drop table public.birthdays;

drop function public.queue_birthday_notifications(date, timestamptz);
drop function public.birthday_push_recipients(date);
drop function public.birthday_occurs_on(integer, integer, date);
drop function public.birthdays_touch_updated_at();

commit;
