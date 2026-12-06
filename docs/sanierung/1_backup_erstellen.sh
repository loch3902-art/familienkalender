#!/usr/bin/env bash
# Vollständige Sicherung des Familienkalenders (Projekt jdqbbyzrlxwfbncckqup)
# Auf deinem Rechner ausführen. Benötigt: Node.js (npx), Datenbankpasswort
# (Dashboard > Project Settings > Database). Liest nur, ändert nichts.
set -euo pipefail
STAMP=$(date +%Y-%m-%d_%H%M)
DIR="familienkalender-backup_$STAMP"
mkdir -p "$DIR"

npx supabase login
npx supabase link --project-ref jdqbbyzrlxwfbncckqup

npx supabase db dump -f "$DIR/1_roles.sql"  --role-only
npx supabase db dump -f "$DIR/2_schema.sql"
npx supabase db dump -f "$DIR/3_data_public.sql" --data-only --use-copy --schema public
npx supabase db dump -f "$DIR/4_data_auth.sql"   --data-only --use-copy --schema auth
npx supabase db dump -f "$DIR/5_data_cron.sql"   --data-only --use-copy --schema cron

# Prüfsummen, damit spätere Veränderungen an den Dateien auffallen
( cd "$DIR" && sha256sum *.sql > SHA256SUMS )
echo "Sicherung liegt in: $DIR"
echo "WICHTIG: Ordner verschlüsselt ablegen (enthält E-Mail-Adressen und Passwort-Hashes)."
