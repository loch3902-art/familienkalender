# Geburtstage

Eigenständiges Modul im Familienkalender. Konzept: Claude-Doc „Geburtstagsfunktion – Bestandsaufnahme und Umsetzungskonzept“ (Projekt-Thread).

## Datenmodell
| Tabelle | Zweck |
|---|---|
| `birthdays` | Eine Zeile je Person (Monat, Tag, optional Jahr). Keine jährlichen Kopien. |
| `birthday_notification_settings` | Ein/Aus je Person und Familie. Keine Zeile = aktiviert. |
| `birthday_notifications` | Versandprotokoll. Eindeutig je Geburtstag, Tag und Gerät (`endpoint`). Bleibt beim Löschen eines Geburtstags erhalten (`birthday_id` wird leer, Name steht in `person_name`). |
| Storage `birthday-photos` | Profilbilder, privat, Pfad `<family_id>/<birthday_id>-<zeit>.jpg`, nur für Mitglieder der Familie. Die App verkleinert auf 256 × 256 px JPEG. |

Schaltjahr: 29.02. wird in Nicht-Schaltjahren am 28.02. angezeigt und benachrichtigt
(`public.birthday_occurs_on` in der Datenbank, `birthdayOccursOn` in `index.html`).

Es gibt keine Altersanzeige. Das Geburtsjahr steht nur im Bearbeitungsformular.

## Versand (swift-handler v5)
* Läuft im bestehenden Minuten-Cron, nach den Termin-Erinnerungen, mit eigener Fehlerbehandlung.
* Nur wenn das Secret `BIRTHDAY_PUSH=on` gesetzt ist (Standard: aus).
* Ab 08:00 Uhr Europe/Berlin wird eingereiht und gesendet, Nachholen bis 21:59 Uhr, danach verfällt die Nachricht (`cancelled`).
* Vor jedem Versand wird erneut geprüft: Geburtstag heute, Mitglied, Gerät gehört noch der Person, Einstellung an.
* Max. 5 Versuche; 404/410 löscht das abgelaufene Abo wie bei Terminen.
* Push enthält `tag` = `birthday-<id>-<datum>`; das Gerät ersetzt eine gleiche Meldung statt sie doppelt zu zeigen.
* Testzeitpunkt per Header `x-test-now` nur mit Secret `ALLOW_TIME_OVERRIDE=1` (nur Testprojekt).

## Versandhistorie abfragen
```sql
select n.occurrence_date, coalesce(n.person_name, concat_ws(' ', b.first_name, b.last_name)) as person, n.user_id, n.status, n.attempts,
       n.sent_at, n.last_error, left(n.endpoint, 40) as geraet
from public.birthday_notifications n
left join public.birthdays b on b.id = n.birthday_id
order by n.occurrence_date desc, n.id;
```

## Einführung in Produktion (je Schritt erst nach Freigabe)
1. `supabase/tests/00_vorher_nachher_snapshot.sql` ausführen.
2. Migration `20261210090000_geburtstage.sql`, dann `20261210090100_geburtstage_aufraeumen.sql`.
3. Snapshot erneut, Zahlen der bestehenden Tabellen müssen gleich sein.
4. Pull Request mergen (Frontend). Geburtstage sind sichtbar, Push noch aus.
5. swift-handler v5 deployen (Secret `BIRTHDAY_PUSH` noch nicht gesetzt), Probelauf mit `x-dry-run: 1`.
6. `BIRTHDAY_PUSH=on` setzen.

Rückfall: `BIRTHDAY_PUSH=off` (sofort), swift-handler v4 erneut deployen, PR revertieren,
`supabase/rollback/20261210090100_…` und `…090000_geburtstage.rollback.sql`.

## Ergänzungen 11.12.2026
* Migration `20261211090000_geburtstag_historie.sql`: Historie bleibt nach dem Löschen erhalten.
* Migration `20261211090100_geburtstag_fotos.sql`: Profilbilder.
* Abmelden ohne Internet: Die App merkt sich das Gerät und entfernt es beim nächsten Start mit Verbindung aus `push_subscriptions`.
* swift-handler unverändert (v5).
