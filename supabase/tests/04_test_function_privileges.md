# Test zu Punkt 4 – Funktionsrechte

1. SQL: `tests/00_vorher_nachher_snapshot.sql` -> Zeilen `fn_exec` müssen nach der Migration `anon=false auth=true` zeigen.
2. API ohne Anmeldung (nur Publishable/anon Key):

       curl -s -X POST "https://jdqbbyzrlxwfbncckqup.supabase.co/rest/v1/rpc/create_family" \
         -H "apikey: <ANON_ODER_PUBLISHABLE_KEY>" -H "Content-Type: application/json" \
         -d '{"p_name":"Test"}'

   Vorher: Fehler "Anmeldung erforderlich". Nachher: `permission denied for function create_family` (Code 42501).
3. In der App: Anmelden, Familie ansehen, Termin anlegen/ändern/löschen, Einladungscode erzeugen,
   mit zweitem Konto Code einlösen. Alles muss wie bisher funktionieren.
