-- Test zu Punkt 3 (nach der Migration). Läuft komplett in einer Transaktion
-- und wird am Ende zurückgerollt – es bleibt nichts zurück.
begin;
  -- Ein vorhandener Job wird probeweise auf 'cancelled' gesetzt
  update public.push_notification_log
     set status = 'cancelled'
   where id = (select min(id) from public.push_notification_log)
  returning id, status;          -- erwartet: 1 Zeile, status = cancelled
  -- Ungültiger Status muss weiterhin abgelehnt werden:
  savepoint s;
  update public.push_notification_log set status = 'quatsch'
   where id = (select min(id) from public.push_notification_log);  -- erwartet: FEHLER 23514
  rollback to savepoint s;
rollback;
