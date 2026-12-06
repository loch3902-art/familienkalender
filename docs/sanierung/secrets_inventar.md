# Inventar der Geheimnisse (nur Namen – Werte gehören in deinen Passwortmanager)

Keine geplante Änderung berührt diese Werte. Sie sind trotzdem nicht im Datenbank-Backup
wiederherstellbar und müssen deshalb einmal separat gesichert werden.

| Ort | Name | Wofür | Woher der Wert kommt |
|---|---|---|---|
| Edge-Function-Secret | CRON_SECRET | schützt swift-handler | selbst erzeugt; muss gleich `cron_secret` im Vault sein |
| Edge-Function-Secret | VAPID_PRIVATE_KEY | signiert Push-Nachrichten | selbst erzeugt; **bei Verlust müssen alle Geräte Push neu aktivieren** |
| Edge-Function-Secret | VAPID_PUBLIC_KEY | steht auch im Frontend | selbst erzeugt |
| Edge-Function-Secret | SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY | automatisch von Supabase | nicht sichern nötig |
| Vault | project_url | URL für den Cron-Aufruf | https://jdqbbyzrlxwfbncckqup.supabase.co |
| Vault | secret_key | API-Key für den Cron-Aufruf | Dashboard > Project Settings > API Keys |
| Vault | cron_secret | Header x-cron-secret | identisch mit CRON_SECRET |
| Datenbank | Passwort der Datenbank | für `db dump` | Dashboard > Project Settings > Database |

Prüfung: Dashboard > Edge Functions > Secrets zeigt die Namen; Dashboard > Integrations > Vault zeigt die drei Einträge.
