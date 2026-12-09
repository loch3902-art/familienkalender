-- =====================================================================
-- Tests Geburtstagsfunktion – NUR im Testprojekt (pqloxbymdsifpscizhnj)
-- mit den Testkonten aus seed_testprojekt.sql ausführen.
-- Alles läuft in einer Transaktion und wird am Ende zurückgerollt.
-- Jeder fehlgeschlagene Test bricht mit "TEST FEHLGESCHLAGEN: ..." ab.
-- Voraussetzung: Push-Abos aus dem Seed plus ein zweites Gerät für A1
--   ('https://push.example.invalid/test-admin-pc').
--   A1 = a0000000-...-0001 (Familie A), A2 = ...-0002 (Familie A),
--   B1 = ...-0003 (Familie B)
-- =====================================================================
begin;

create temporary table _ergebnis (test text, ok boolean) on commit drop;
grant all on _ergebnis to authenticated, anon, service_role;

-- ---------------------------------------------------------------------
-- 1. Schaltjahrregel
-- ---------------------------------------------------------------------
do $$
begin
  assert public.birthday_occurs_on(2, 29, date '2027-02-28'),     'TEST FEHLGESCHLAGEN: 29.02. -> 28.02.2027';
  assert not public.birthday_occurs_on(2, 29, date '2028-02-28'), 'TEST FEHLGESCHLAGEN: 29.02. nicht am 28.02.2028';
  assert public.birthday_occurs_on(2, 29, date '2028-02-29'),     'TEST FEHLGESCHLAGEN: 29.02.2028';
  assert not public.birthday_occurs_on(2, 29, date '2100-03-01'), 'TEST FEHLGESCHLAGEN: 2100 kein 01.03.';
  assert public.birthday_occurs_on(2, 29, date '2100-02-28'),     'TEST FEHLGESCHLAGEN: 2100 ist kein Schaltjahr';
  assert public.birthday_occurs_on(2, 28, date '2027-02-28'),     'TEST FEHLGESCHLAGEN: 28.02. normal';
  assert public.birthday_occurs_on(12, 31, date '2026-12-31'),    'TEST FEHLGESCHLAGEN: 31.12.';
  assert not public.birthday_occurs_on(1, 1, date '2026-12-31'),  'TEST FEHLGESCHLAGEN: 01.01. nicht am 31.12.';
  insert into _ergebnis values ('Schaltjahrregel', true);
end $$;

-- ---------------------------------------------------------------------
-- 2. Prüfregeln der Tabelle (als Datenbankbesitzer)
-- ---------------------------------------------------------------------
do $$
declare
  fam uuid := 'f0000000-0000-4000-8000-00000000000a';
  usr uuid := 'a0000000-0000-4000-8000-000000000001';
  bad record;
begin
  for bad in
    select * from (values
      ('31.04.',          4, 31, null::int, 'Anna'),
      ('30.02.',          2, 30, null,      'Anna'),
      ('29.02.2023',      2, 29, 2023,      'Anna'),
      ('Monat 13',       13,  1, null,      'Anna'),
      ('Vorname leer',    5,  5, null,      '   ')
    ) v(fall, m, d, y, vorname)
  loop
    begin
      insert into public.birthdays (family_id, first_name, birth_month, birth_day, birth_year, created_by)
      values (fam, bad.vorname, bad.m, bad.d, bad.y, usr);
      raise exception 'TEST FEHLGESCHLAGEN: % wurde akzeptiert', bad.fall;
    exception when check_violation then null;
    end;
  end loop;

  insert into public.birthdays (family_id, first_name, birth_month, birth_day, birth_year, created_by)
  values (fam, 'Ohne Jahr', 2, 29, null, usr), (fam, 'Mit Schaltjahr', 2, 29, 2024, usr);
  begin
    insert into public.birthdays (family_id, first_name, birth_month, birth_day, category, created_by)
    values (fam, 'Falsche Kategorie', 1, 1, 'Kollegen', usr);
    raise exception 'TEST FEHLGESCHLAGEN: unbekannte Kategorie akzeptiert';
  exception when check_violation then null;
  end;
  insert into _ergebnis values ('Prüfregeln', true);
end $$;

-- Testgeburtstage: heute (Berlin) in A und in B
insert into public.birthdays (id, family_id, first_name, last_name, birth_month, birth_day, created_by)
select 'b0000000-0000-4000-8000-00000000000a', 'f0000000-0000-4000-8000-00000000000a', 'Anna', 'Müller',
       extract(month from (now() at time zone 'Europe/Berlin'))::int,
       extract(day   from (now() at time zone 'Europe/Berlin'))::int,
       'a0000000-0000-4000-8000-000000000001';
insert into public.birthdays (id, family_id, first_name, birth_month, birth_day, created_by)
select 'b0000000-0000-4000-8000-00000000000b', 'f0000000-0000-4000-8000-00000000000b', 'Bernd',
       extract(month from (now() at time zone 'Europe/Berlin'))::int,
       extract(day   from (now() at time zone 'Europe/Berlin'))::int,
       'a0000000-0000-4000-8000-000000000003';

-- ---------------------------------------------------------------------
-- 3. RLS als A2 (Familie A)
-- ---------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  json_build_object('sub', 'a0000000-0000-4000-8000-000000000002', 'role', 'authenticated')::text, true);

do $$
declare n int;
begin
  select count(*) into n from public.birthdays where family_id = 'f0000000-0000-4000-8000-00000000000b';
  assert n = 0, 'TEST FEHLGESCHLAGEN: A2 sieht Geburtstage von Familie B';
  select count(*) into n from public.birthdays where id = 'b0000000-0000-4000-8000-00000000000a';
  assert n = 1, 'TEST FEHLGESCHLAGEN: A2 sieht Geburtstag der eigenen Familie nicht';

  -- anlegen im eigenen Haushalt
  insert into public.birthdays (family_id, first_name, birth_month, birth_day)
  values ('f0000000-0000-4000-8000-00000000000a', 'Neu von A2', 3, 3);

  -- anlegen im fremden Haushalt
  begin
    insert into public.birthdays (family_id, first_name, birth_month, birth_day)
    values ('f0000000-0000-4000-8000-00000000000b', 'Einbruch', 3, 3);
    raise exception 'TEST FEHLGESCHLAGEN: A2 konnte in Familie B anlegen';
  exception when insufficient_privilege then null;
  end;

  -- fremden Ersteller vortäuschen
  begin
    insert into public.birthdays (family_id, first_name, birth_month, birth_day, created_by)
    values ('f0000000-0000-4000-8000-00000000000a', 'Fake', 3, 3, 'a0000000-0000-4000-8000-000000000001');
    raise exception 'TEST FEHLGESCHLAGEN: created_by fremd akzeptiert';
  exception when insufficient_privilege then null;
  end;

  -- ändern im eigenen Haushalt (auch fremd angelegt)
  update public.birthdays set note = 'geändert' where id = 'b0000000-0000-4000-8000-00000000000a';
  get diagnostics n = row_count;
  assert n = 1, 'TEST FEHLGESCHLAGEN: A2 kann Geburtstag der Familie nicht ändern';

  -- fremden Haushalt ändern / löschen: keine Zeile betroffen
  update public.birthdays set note = 'x' where id = 'b0000000-0000-4000-8000-00000000000b';
  get diagnostics n = row_count;
  assert n = 0, 'TEST FEHLGESCHLAGEN: A2 ändert Familie B';
  delete from public.birthdays where id = 'b0000000-0000-4000-8000-00000000000b';
  get diagnostics n = row_count;
  assert n = 0, 'TEST FEHLGESCHLAGEN: A2 löscht in Familie B';

  -- family_id / created_by nicht änderbar
  begin
    update public.birthdays set family_id = 'f0000000-0000-4000-8000-00000000000b'
    where id = 'b0000000-0000-4000-8000-00000000000a';
    raise exception 'TEST FEHLGESCHLAGEN: family_id änderbar';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.birthdays set created_by = 'a0000000-0000-4000-8000-000000000002'
    where id = 'b0000000-0000-4000-8000-00000000000a';
    raise exception 'TEST FEHLGESCHLAGEN: created_by änderbar';
  exception when insufficient_privilege then null;
  end;

  -- eigene Einstellung: anlegen und lesen; fremde nicht
  insert into public.birthday_notification_settings (family_id, user_id, enabled)
  values ('f0000000-0000-4000-8000-00000000000a', 'a0000000-0000-4000-8000-000000000002', true);
  begin
    insert into public.birthday_notification_settings (family_id, user_id, enabled)
    values ('f0000000-0000-4000-8000-00000000000a', 'a0000000-0000-4000-8000-000000000001', false);
    raise exception 'TEST FEHLGESCHLAGEN: fremde Einstellung angelegt';
  exception when insufficient_privilege then null;
  end;

  -- Protokoll und Versandfunktionen gesperrt
  begin
    perform count(*) from public.birthday_notifications;
    raise exception 'TEST FEHLGESCHLAGEN: Protokoll für App lesbar';
  exception when insufficient_privilege then null;
  end;
  begin
    perform * from public.birthday_push_recipients(current_date);
    raise exception 'TEST FEHLGESCHLAGEN: Empfängerliste für App aufrufbar';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.queue_birthday_notifications(current_date, now());
    raise exception 'TEST FEHLGESCHLAGEN: Einreihen für App aufrufbar';
  exception when insufficient_privilege then null;
  end;

  insert into _ergebnis values ('RLS Familie A/B', true);
end $$;

-- anon sieht nichts
reset role;
set local role anon;
do $$
begin
  begin
    perform count(*) from public.birthdays;
    raise exception 'TEST FEHLGESCHLAGEN: anon liest birthdays';
  exception when insufficient_privilege then null;
  end;
  insert into _ergebnis values ('anon gesperrt', true);
end $$;

-- ---------------------------------------------------------------------
-- 4. Empfänger und Einreihen (wie swift-handler mit service_role)
-- ---------------------------------------------------------------------
reset role;
set local role service_role;
do $$
declare
  heute date := (now() at time zone 'Europe/Berlin')::date;
  um8   timestamptz := (heute + time '08:00') at time zone 'Europe/Berlin';
  n int;
begin
  -- Familie A: A1 mit 2 Geräten, A2 mit 1 Gerät; Familie B: B1 mit 1 Gerät
  select count(*) into n from public.birthday_push_recipients(heute)
   where birthday_id = 'b0000000-0000-4000-8000-00000000000a';
  assert n = 3, format('TEST FEHLGESCHLAGEN: erwartet 3 Empfänger-Geräte für Anna, erhalten %s', n);

  n := public.queue_birthday_notifications(heute, um8);
  assert n = 4, format('TEST FEHLGESCHLAGEN: erwartet 4 eingereihte Nachrichten, erhalten %s', n);

  -- wiederholter Lauf: nichts Neues
  n := public.queue_birthday_notifications(heute, um8);
  assert n = 0, format('TEST FEHLGESCHLAGEN: zweiter Lauf reihte %s ein', n);

  -- Familie B bekommt nur Bernd, Familie A nur Anna
  select count(*) into n from public.birthday_notifications
   where family_id = 'f0000000-0000-4000-8000-00000000000b'
     and birthday_id <> 'b0000000-0000-4000-8000-00000000000b';
  assert n = 0, 'TEST FEHLGESCHLAGEN: Vermischung der Familien';

  insert into _ergebnis values ('Einreihen idempotent', true);
end $$;

-- Einstellung aus (A1) -> fällt aus der Empfängerliste.
-- Mitglied ohne registriertes Gerät (wie nach dem Abmelden: Abo gelöscht) -> kein Empfänger.
reset role;
insert into public.birthday_notification_settings (family_id, user_id, enabled)
values ('f0000000-0000-4000-8000-00000000000a', 'a0000000-0000-4000-8000-000000000001', false)
on conflict (family_id, user_id) do update set enabled = excluded.enabled;
insert into public.family_members (family_id, user_id, role)
values ('f0000000-0000-4000-8000-00000000000a', 'a0000000-0000-4000-8000-000000000004', 'member');

set local role service_role;
do $$
declare n int; u uuid;
begin
  select count(*), max(user_id::text)::uuid into n, u
    from public.birthday_push_recipients((now() at time zone 'Europe/Berlin')::date)
   where birthday_id = 'b0000000-0000-4000-8000-00000000000a';
  assert n = 1 and u = 'a0000000-0000-4000-8000-000000000002',
    format('TEST FEHLGESCHLAGEN: erwartet nur A2 als Empfänger, erhalten %s Geräte', n);
  insert into _ergebnis values ('Einstellung aus / ohne Gerät', true);
end $$;

reset role;
select * from _ergebnis;

rollback;
