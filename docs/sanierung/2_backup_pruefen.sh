#!/usr/bin/env bash
# Prüft eine Sicherung: Prüfsummen, Vollständigkeit der Struktur, Zeilenzahlen je Tabelle.
# Aufruf: ./2_backup_pruefen.sh familienkalender-backup_<datum>
set -euo pipefail
DIR="$1"
cd "$DIR"

echo "== 1. Prüfsummen =="
sha256sum -c SHA256SUMS

echo "== 2. Struktur vollständig? =="
for obj in "TABLE public.families" "TABLE public.family_members" "TABLE public.calendar_events" \
           "TABLE public.family_invites" "TABLE public.push_subscriptions" "TABLE public.push_notification_log" \
           "FUNCTION public.create_family" "FUNCTION public.create_family_invite" "FUNCTION public.join_family" \
           "FUNCTION public.is_family_member" "FUNCTION public.can_add_self_to_family"; do
  if grep -q "CREATE ${obj}" 2_schema.sql || grep -q "CREATE OR REPLACE ${obj}" 2_schema.sql; then
    echo "OK      $obj"; else echo "FEHLT   $obj"; fi
done
echo "RLS-Policies im Schema: $(grep -c '^CREATE POLICY' 2_schema.sql) (erwartet: 13)"

echo "== 3. Zeilen je Tabelle in der Sicherung =="
count_rows () {   # zählt Zeilen zwischen 'COPY <tabelle> ... FROM stdin;' und '\.'
  awk -v t="$2" '
    $0 ~ "^COPY \"?"t"\"? " || $0 ~ "^COPY "t" " {inblk=1; next}
    inblk && $0=="\\." {inblk=0; next}
    inblk {n++}
    END {print n+0}' "$1"
}
for t in public.families public.family_members public.calendar_events public.family_invites \
         public.push_subscriptions public.push_notification_log; do
  printf "%-32s %s\n" "$t" "$(count_rows 3_data_public.sql "$t")"
done
for t in auth.users auth.identities; do
  printf "%-32s %s\n" "$t" "$(count_rows 4_data_auth.sql "$t")"
done
printf "%-32s %s\n" "cron.job" "$(count_rows 5_data_cron.sql cron.job)"
echo
echo "Diese Zahlen mit dem Ergebnis von zaehlung_produktion.sql vergleichen (gleicher Zeitpunkt)."
