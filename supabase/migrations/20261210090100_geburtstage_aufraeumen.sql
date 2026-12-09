-- Monatlicher Aufräumjob für das Geburtstags-Versandprotokoll:
-- löscht Einträge, deren Geburtstag mehr als 2 Jahre zurückliegt
-- (am 1. des Monats, 03:45 UTC). Berührt keine anderen Tabellen und
-- ändert die bestehenden Cron-Jobs nicht.
select cron.schedule(
  'geburtstag-protokoll-aufraeumen',
  '45 3 1 * *',
  $$delete from public.birthday_notifications where occurrence_date < current_date - interval '2 years'$$
);
