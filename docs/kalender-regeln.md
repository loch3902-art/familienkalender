# Kalenderwochen, Feiertage und Schulferien (Baden-Württemberg)

Alles wird **im Gerät** berechnet. Es gibt dafür keine Datenbanktabelle, keine
Edge Function und keine externe API. Die App funktioniert auch offline.

| Datei | Inhalt |
|---|---|
| `js/kalender-regeln.js` | ISO-8601-Kalenderwoche, Osterformel, 12 Feiertage BW, schulfreie Tage, Ferien-Abfrage |
| `js/schulferien-bw.js` | Offizielle Ferientermine des Kultusministeriums BW |
| `tests/kalender-regeln.test.mjs` | Tests: `node tests/kalender-regeln.test.mjs` |

## Kalenderwochen
ISO 8601: Woche beginnt Montag, KW 1 ist die Woche mit dem ersten Donnerstag.
Jahre mit KW 53: 2026, 2032, 2037. Geprüft gegen Python `isocalendar()` für alle Tage 1990–2060.

## Feiertage
Gesetzlich (rot): Neujahr, Heilige Drei Könige, Karfreitag, Ostermontag, Tag der Arbeit,
Christi Himmelfahrt, Pfingstmontag, Fronleichnam, Tag der Deutschen Einheit, Allerheiligen,
1. und 2. Weihnachtsfeiertag. Bewegliche Tage werden aus Ostersonntag (Gauß-Formel) berechnet.

Schulfrei (rot, gepunktet unterstrichen, abschaltbar): Gründonnerstag, Reformationsfest (31.10.).
Diese sind **keine** gesetzlichen Feiertage. Die Einstellung wird nur im Gerät gespeichert.

## Schulferien
Quelle: https://km.baden-wuerttemberg.de/de/service/ferien

Eingetragen: Sommerferien 2026 bis Sommerferien 2030. Die Ferien des Schuljahres 2025/26
(außer Sommer 2026) stehen nicht mehr auf der KM-Seite und sind deshalb nicht enthalten.
Bewegliche Ferientage und Fasnachtsferien legt jede Schule selbst fest; sie werden **nicht** angezeigt.

Für Monate ohne Daten zeigt die App: „Für diesen Monat sind keine offiziellen Schulferien eingetragen.“

### Neue Ferientermine eintragen
1. Termine auf der KM-Seite nachlesen (nichts schätzen, nichts von Drittseiten).
2. In `js/schulferien-bw.js` je Ferienart eine Zeile ergänzen: `schuljahr`, `art`, `start` (erster Ferientag),
   `end` (letzter Ferientag), `bundesland`, `quelle`, `stand`. `SCHULFERIEN_STAND` auf das Abrufdatum setzen.
3. In `tests/kalender-regeln.test.mjs` die erwartete Abdeckung (`FERIEN_ABDECKUNG`) anpassen und `node tests/kalender-regeln.test.mjs` ausführen.
4. In `sw.js` die Cache-Version erhöhen, Pull Request mit Link zur Quelle öffnen.
