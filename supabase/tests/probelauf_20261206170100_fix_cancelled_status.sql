-- PROBELAUF für 20261206170100_fix_cancelled_status
-- Führt die Migration in einer Transaktion aus, prüft das Ergebnis und macht
-- am Ende ALLES rückgängig (ROLLBACK). In Produktion bleibt nichts zurück.
-- Hinweis: Während des Probelaufs (wenige Millisekunden) sind die betroffenen
-- Tabellen kurz gesperrt.
begin;
-- Punkt 3: Status 'cancelled' im Erinnerungsprotokoll erlauben
-- Die Edge Function swift-handler setzt diesen Status bereits; bisher lehnte
-- die Datenbank ihn ab. Bestehende Zeilen bleiben unverändert gültig.

alter table public.push_notification_log
  drop constraint push_notification_log_status_check;

alter table public.push_notification_log
  add constraint push_notification_log_status_check
  check (status = any (array['pending'::text, 'processing'::text, 'sent'::text,
                             'failed'::text, 'cancelled'::text]));


-- ===== Prüfungen =====
select pg_get_constraintdef(oid) as neue_regel from pg_constraint where conname='push_notification_log_status_check';
select status, count(*) from public.push_notification_log group by status;  -- muss unverändert sein

rollback;  -- NICHT durch commit ersetzen
