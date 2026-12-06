-- Punkt 3: Status 'cancelled' im Erinnerungsprotokoll erlauben
-- Die Edge Function swift-handler setzt diesen Status bereits; bisher lehnte
-- die Datenbank ihn ab. Bestehende Zeilen bleiben unverändert gültig.
begin;

alter table public.push_notification_log
  drop constraint push_notification_log_status_check;

alter table public.push_notification_log
  add constraint push_notification_log_status_check
  check (status = any (array['pending'::text, 'processing'::text, 'sent'::text,
                             'failed'::text, 'cancelled'::text]));

commit;
