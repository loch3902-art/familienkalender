-- Rückfall zu Punkt 3
-- Zeilen mit 'cancelled' würden die alte Regel verletzen. Sie werden deshalb
-- auf 'failed' gesetzt (Inhalt bleibt erhalten, Hinweis in last_error).
begin;

update public.push_notification_log
   set status = 'failed',
       locked_until = null,
       last_error = coalesce(last_error || ' | ', '') || 'cancelled (Rückfall auf alte Statusregel)'
 where status = 'cancelled';

alter table public.push_notification_log
  drop constraint push_notification_log_status_check;

alter table public.push_notification_log
  add constraint push_notification_log_status_check
  check (status = any (array['pending'::text, 'processing'::text, 'sent'::text, 'failed'::text]));

commit;
