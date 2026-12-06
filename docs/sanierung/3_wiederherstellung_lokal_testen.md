# Wiederherstellung prüfen – ohne zweites Supabase-Projekt

Ein Backup ist erst überprüft, wenn es sich einspielen lässt. Ohne Testprojekt geht das lokal
mit Docker und der Supabase CLI (eine komplette Supabase-Instanz auf deinem Rechner, nichts in der Cloud).

    npx supabase init            # einmalig, in einem leeren Ordner
    npx supabase start           # startet lokale Datenbank (Docker nötig)
    DB=postgresql://postgres:postgres@127.0.0.1:54322/postgres

    psql "$DB" -v ON_ERROR_STOP=1 -f familienkalender-backup_<datum>/2_schema.sql
    psql "$DB" -v ON_ERROR_STOP=1 -c "set session_replication_role = replica" \
         -f familienkalender-backup_<datum>/4_data_auth.sql \
         -f familienkalender-backup_<datum>/3_data_public.sql
    psql "$DB" -f zaehlung_produktion.sql      # Zahlen müssen der Produktion entsprechen

    # Anmeldung testen: lokales Studio http://127.0.0.1:54323 > Authentication > Users
    # Die Benutzer müssen sichtbar sein; Login über die App gegen die lokale URL ist optional.

    npx supabase stop --no-backup  # lokale Instanz wieder entfernen

Hinweise
- `session_replication_role = replica` schaltet beim Einspielen Trigger/Fremdschlüsselprüfungen
  ab, damit die Reihenfolge der Tabellen egal ist.
- Nicht enthalten und separat zu sichern: Vault-Werte (verschlüsselt, an das Projekt gebunden),
  Edge-Function-Secrets, Edge-Function-Code, Auth-Einstellungen im Dashboard.
