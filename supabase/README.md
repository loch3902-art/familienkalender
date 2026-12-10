# Datenbank und Edge Function des Familienkalenders

Supabase-Projekt: `jdqbbyzrlxwfbncckqup`

| Ordner | Inhalt |
|---|---|
| `migrations/` | Versionierte Migrationen. `20261206170000_baseline.sql` beschreibt den Stand vom 06.12.2026 und wird in Produktion **nicht ausgeführt**, sondern nur mit `supabase migration repair 20261206170000 --status applied` eingetragen. |
| `rollback/` | Zu jeder Migration das Rückfall-Skript mit gleichem Namen. |
| `tests/` | Snapshot, Strukturvergleich, Probeläufe (enden mit `ROLLBACK`), RLS- und Rechte-Tests. |
| `functions/swift-handler/` | Edge Function für Push-Erinnerungen und Geburtstags-Push (v5, Geburtstage hinter Schalter `BIRTHDAY_PUSH`). Live ist v4. |

Regeln: Jede Produktionsänderung nur nach ausdrücklicher Freigabe; vorher und nachher `tests/00_vorher_nachher_snapshot.sql`.
Sicherungen (`docs/sanierung/1_backup_erstellen.sh`) gehören **nicht** in dieses öffentliche Repository.

Geburtstagsfunktion: siehe `docs/geburtstage.md`. Feiertage, Ferien, KW (ohne Datenbank): `docs/kalender-regeln.md`.
