# Datenbank und Edge Function des Familienkalenders

Supabase-Projekt: `jdqbbyzrlxwfbncckqup`

| Ordner | Inhalt |
|---|---|
| `migrations/` | Versionierte Migrationen. `20261206170000_baseline.sql` beschreibt den Stand vom 06.12.2026 und wird in Produktion **nicht ausgeführt**, sondern nur mit `supabase migration repair 20261206170000 --status applied` eingetragen. |
| `rollback/` | Zu jeder Migration das Rückfall-Skript mit gleichem Namen. |
| `tests/` | Snapshot, Strukturvergleich, Probeläufe (enden mit `ROLLBACK`), RLS- und Rechte-Tests. |
| `functions/swift-handler/` | Edge Function für Push-Erinnerungen (Vorschlag v4, noch nicht deployt). |

Regeln: Jede Produktionsänderung nur nach ausdrücklicher Freigabe; vorher und nachher `tests/00_vorher_nachher_snapshot.sql`.
Sicherungen (`docs/sanierung/1_backup_erstellen.sh`) gehören **nicht** in dieses öffentliche Repository.
