// swift-handler v5: Termin-Erinnerungen (unverändert wie v4) + Geburtstage
// Änderungen gegenüber v3 sind mit "NEU v4" markiert, die Geburtstags-
// Erweiterung mit "NEU v5". Der Termin-Teil ist gegenüber v4 unverändert.
import { createClient } from "npm:@supabase/supabase-js@2";
import * as webpush from "jsr:@negrel/webpush@0.5.0";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const CRON_SECRET = Deno.env.get("CRON_SECRET") ?? "";
const VAPID_PRIVATE_KEY = Deno.env.get("VAPID_PRIVATE_KEY")!;
const VAPID_PUBLIC_KEY = Deno.env.get("VAPID_PUBLIC_KEY")!;

// NEU v4: Kontaktadresse optional als Secret VAPID_CONTACT, sonst bisheriger Wert
const CONTACT_EMAIL =
  Deno.env.get("VAPID_CONTACT") ?? "https://github.com/loch3902-art/familienkalender";
const MAX_ATTEMPTS = 5;
const CATCHUP_HOURS = 24;
const LOCK_MINUTES = 5;
const LOOKAHEAD_DAYS = 8;
const JOB_LIMIT = 100;
const PUSH_TIMEOUT_MS = 10_000; // NEU v4: kein Hängenbleiben bei langsamen Push-Diensten
const SEND_CONCURRENCY = 5;     // NEU v4: begrenzte Parallelität
const TIME_ZONE = "Europe/Berlin";

// NEU v5: Geburtstage. Schalter als Secret BIRTHDAY_PUSH=on (Standard: aus).
const BIRTHDAY_PUSH = (Deno.env.get("BIRTHDAY_PUSH") ?? "off").trim().toLowerCase() === "on";
// NEU v5: Testzeitpunkt per Header x-test-now – NUR wenn ALLOW_TIME_OVERRIDE=1
// gesetzt ist (ausschließlich im Testprojekt, nie in Produktion).
const ALLOW_TIME_OVERRIDE = Deno.env.get("ALLOW_TIME_OVERRIDE") === "1";
const BIRTHDAY_FIRST_HOUR = 8;  // Versand ab 08:00 Uhr (Europe/Berlin)
const BIRTHDAY_LAST_HOUR = 21;  // Nachholen bis 21:59 Uhr, danach verfällt die Nachricht

const ALLOWED_REMINDERS = [15, 30, 60, 1440, 10080];

const supabase = createClient(SUPABASE_URL, SERVICE_KEY, {
  auth: {
    autoRefreshToken: false,
    persistSession: false,
  },
});

function decodeBase64Url(value: string): Uint8Array {
  const normalized = value.replace(/-/g, "+").replace(/_/g, "/");
  const padded =
    normalized + "=".repeat((4 - normalized.length % 4) % 4);

  return Uint8Array.from(atob(padded), (c) => c.charCodeAt(0));
}

function toBase64Url(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes))
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/g, "");
}

function getVapidKeys(): webpush.ExportedVapidKeys {
  const privateValue = VAPID_PRIVATE_KEY.trim();
  const publicValue = VAPID_PUBLIC_KEY.trim();

  const parseJson = (
    value: string,
    label: string,
  ): Record<string, unknown> | null => {
    if (!value.startsWith("{")) return null;

    try {
      const parsed: unknown = JSON.parse(value);

      if (
        !parsed ||
        typeof parsed !== "object" ||
        Array.isArray(parsed)
      ) {
        throw new Error("kein JSON-Objekt");
      }

      return parsed as Record<string, unknown>;
    } catch (error) {
      throw new Error(`${label} ist kein gültiges JSON: ${String(error)}`);
    }
  };

  const isP256PublicJwk = (value: Record<string, unknown>) =>
    value.kty === "EC" &&
    value.crv === "P-256" &&
    typeof value.x === "string" &&
    typeof value.y === "string";

  const privateJson = parseJson(privateValue, "VAPID_PRIVATE_KEY");
  const publicJson = parseJson(publicValue, "VAPID_PUBLIC_KEY");

  if (privateJson?.privateKey && privateJson?.publicKey) {
    return privateJson as unknown as webpush.ExportedVapidKeys;
  }

  if (privateJson && publicJson) {
    if (
      privateJson.kty !== "EC" ||
      privateJson.crv !== "P-256" ||
      typeof privateJson.d !== "string" ||
      !isP256PublicJwk(publicJson)
    ) {
      throw new Error(
        "Die VAPID-JWK-Schlüssel sind unvollständig oder kein P-256-Schlüsselpaar.",
      );
    }

    return {
      privateKey: privateJson,
      publicKey: publicJson,
    } as webpush.ExportedVapidKeys;
  }

  if (privateJson && !publicJson) {
    if (
      privateJson.kty !== "EC" ||
      privateJson.crv !== "P-256" ||
      typeof privateJson.d !== "string" ||
      typeof privateJson.x !== "string" ||
      typeof privateJson.y !== "string"
    ) {
      throw new Error(
        "VAPID_PRIVATE_KEY enthält keinen vollständigen P-256-JWK-Schlüssel.",
      );
    }

    return {
      privateKey: privateJson,
      publicKey: {
        kty: "EC",
        crv: "P-256",
        x: privateJson.x,
        y: privateJson.y,
        ext: true,
      },
    } as webpush.ExportedVapidKeys;
  }

  const privateBytes = decodeBase64Url(privateValue);

  if (privateBytes.length !== 32) {
    throw new Error(
      "VAPID_PRIVATE_KEY muss ein 32-Byte-Base64URL-Schlüssel oder ein P-256-JWK sein.",
    );
  }

  let x: string;
  let y: string;

  if (publicJson) {
    if (!isP256PublicJwk(publicJson)) {
      throw new Error(
        "VAPID_PUBLIC_KEY enthält keinen gültigen P-256-JWK-Schlüssel.",
      );
    }

    x = publicJson.x as string;
    y = publicJson.y as string;
  } else {
    const publicBytes = decodeBase64Url(publicValue);

    if (publicBytes.length !== 65 || publicBytes[0] !== 4) {
      throw new Error(
        "VAPID_PUBLIC_KEY muss ein gültiger 65-Byte-Base64URL-Punkt oder ein P-256-JWK sein.",
      );
    }

    x = toBase64Url(publicBytes.slice(1, 33));
    y = toBase64Url(publicBytes.slice(33, 65));
  }

  return {
    privateKey: {
      kty: "EC",
      crv: "P-256",
      d: toBase64Url(privateBytes),
      x,
      y,
      ext: true,
    },
    publicKey: {
      kty: "EC",
      crv: "P-256",
      x,
      y,
      ext: true,
    },
  } as webpush.ExportedVapidKeys;
}

// NEU v4: Vergleich des Cron-Secrets in konstanter Zeit
function safeEqual(a: string, b: string): boolean {
  const enc = new TextEncoder();
  const x = enc.encode(a);
  const y = enc.encode(b);
  let diff = x.length ^ y.length;
  const len = Math.max(x.length, y.length);
  for (let i = 0; i < len; i++) diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  return diff === 0;
}

// NEU v4: Zeitlimit für einzelne Push-Zustellungen
function withTimeout<T>(promise: Promise<T>, ms: number): Promise<T> {
  let timer: number | undefined;
  const timeout = new Promise<never>((_, reject) => {
    timer = setTimeout(
      () => reject(new Error(`Zeitüberschreitung nach ${ms} ms`)),
      ms,
    );
  });
  return Promise.race([promise, timeout]).finally(() => clearTimeout(timer));
}

// NEU v4: begrenzte Parallelität
async function runPool<T>(
  items: T[],
  size: number,
  worker: (item: T) => Promise<void>,
): Promise<void> {
  let index = 0;
  const runners = Array.from(
    { length: Math.min(size, items.length) },
    async () => {
      while (index < items.length) {
        const item = items[index++];
        await worker(item);
      }
    },
  );
  await Promise.all(runners);
}

// NEU v4: verständlicher Nachrichtentext statt immer "beginnt bald"
function reminderBody(title: string, startsAt: Date): string {
  const minutesLeft = Math.max(
    1,
    Math.round((startsAt.getTime() - Date.now()) / 60_000),
  );
  let relative: string;
  if (minutesLeft < 90) relative = `in ${minutesLeft} Min.`;
  else if (minutesLeft < 36 * 60) {
    relative = `in ${Math.round(minutesLeft / 60)} Std.`;
  } else relative = `in ${Math.round(minutesLeft / 1440)} Tagen`;

  const when = new Intl.DateTimeFormat("de-DE", {
    timeZone: TIME_ZONE,
    weekday: "short",
    day: "2-digit",
    month: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
  }).format(startsAt);

  return `${title} beginnt ${relative} (${when} Uhr).`;
}

// NEU v4: Statusänderungen immer mit Fehlerprüfung
async function setJob(
  id: number,
  fields: Record<string, unknown>,
): Promise<boolean> {
  const { error } = await supabase
    .from("push_notification_log")
    .update(fields)
    .eq("id", id);
  if (error) {
    console.error(`Status für Job ${id} konnte nicht gespeichert werden:`, error);
    return false;
  }
  return true;
}

// ---------------------------------------------------------------------
// NEU v5: Geburtstage
// ---------------------------------------------------------------------

// Datum und Uhrzeit in Europe/Berlin (sommerzeitsicher)
function berlinParts(ms: number): { date: string; hour: number } {
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat("en-CA", {
      timeZone: TIME_ZONE,
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
      hour: "2-digit",
      hourCycle: "h23",
    }).formatToParts(new Date(ms)).map((p) => [p.type, p.value]),
  );
  return { date: `${parts.year}-${parts.month}-${parts.day}`, hour: Number(parts.hour) };
}

// Berliner Ortszeit (Datum + Stunde) als UTC-Zeitpunkt
function berlinToUtc(date: string, hour: number): Date {
  const [y, m, d] = date.split("-").map(Number);
  const guess = Date.UTC(y, m - 1, d, hour);
  const offsetAt = (ms: number) => {
    const p = Object.fromEntries(
      new Intl.DateTimeFormat("en-CA", {
        timeZone: TIME_ZONE,
        year: "numeric",
        month: "2-digit",
        day: "2-digit",
        hour: "2-digit",
        minute: "2-digit",
        hourCycle: "h23",
      }).formatToParts(new Date(ms)).map((x) => [x.type, x.value]),
    );
    return Date.UTC(+p.year, +p.month - 1, +p.day, +p.hour, +p.minute) - ms;
  };
  let result = guess - offsetAt(guess);
  result = guess - offsetAt(result); // zweiter Schritt für Tage mit Zeitumstellung
  return new Date(result);
}

function nextDay(date: string): string {
  const [y, m, d] = date.split("-").map(Number);
  return new Date(Date.UTC(y, m - 1, d + 1)).toISOString().slice(0, 10);
}

function birthdayBody(firstName: string, lastName: string | null): string {
  const name = [firstName, lastName].filter((x) => x && x.trim()).join(" ").trim();
  return `Heute hat ${name} Geburtstag! 🎂 Vergiss nicht zu gratulieren.`;
}

type BirthdayJob = {
  id: number;
  birthday_id: string;
  user_id: string;
  endpoint: string;
  attempts: number;
};

type BirthdayStats = {
  enabled: boolean;
  window: boolean;
  today?: string;
  queued: number;
  expired: number;
  processed: number;
  sent: number;
  failed: number;
  cancelled: number;
  errors: number;
  plan?: { job: number; action: string }[];
};

async function setBirthdayJob(id: number, fields: Record<string, unknown>): Promise<boolean> {
  const { error } = await supabase
    .from("birthday_notifications")
    .update(fields)
    .eq("id", id);
  if (error) {
    console.error(`Status für Geburtstags-Job ${id} konnte nicht gespeichert werden:`, error);
    return false;
  }
  return true;
}

// Läuft NACH den Termin-Erinnerungen, eigene Fehlerbehandlung:
// ein Fehler hier beeinflusst den Termin-Versand nie.
async function processBirthdays(
  appServer: webpush.ApplicationServer,
  dryRun: boolean,
  nowMs: number,
): Promise<BirthdayStats> {
  const stats: BirthdayStats = {
    enabled: BIRTHDAY_PUSH,
    window: false,
    queued: 0,
    expired: 0,
    processed: 0,
    sent: 0,
    failed: 0,
    cancelled: 0,
    errors: 0,
  };
  if (!BIRTHDAY_PUSH) return stats;

  const { date: today, hour } = berlinParts(nowMs);
  stats.today = today;
  const nowIso = new Date(nowMs).toISOString();
  const inWindow = hour >= BIRTHDAY_FIRST_HOUR && hour <= BIRTHDAY_LAST_HOUR;

  // 1. Offene Nachrichten vergangener Tage (und nach 21:59 auch von heute)
  //    verfallen: Push gibt es nur am Geburtstag selbst.
  if (!dryRun) {
    let query = supabase
      .from("birthday_notifications")
      .update({ status: "cancelled", last_error: "Geburtstag vorbei, nicht mehr gesendet.", locked_until: null })
      .in("status", ["pending", "processing", "failed"]);
    query = inWindow ? query.lt("occurrence_date", today) : query.lte("occurrence_date", today);
    // erschöpfte Fehlversuche bleiben als "failed" in der Historie sichtbar
    query = query.lt("attempts", MAX_ATTEMPTS);
    const { data, error } = await query.select("id");
    if (error) {
      console.error("Abgelaufene Geburtstags-Nachrichten konnten nicht beendet werden:", error);
      stats.errors++;
    } else stats.expired = data?.length ?? 0;
  }
  if (!inWindow) return stats;
  stats.window = true;

  // 2. Einreihen (idempotent über birthday_notifications_once_per_device)
  const scheduledFor = berlinToUtc(today, BIRTHDAY_FIRST_HOUR).toISOString();
  if (dryRun) {
    const { data, error } = await supabase.rpc("birthday_push_recipients", { p_date: today });
    if (error) {
      console.error("Geburtstags-Empfänger konnten nicht geladen werden:", error);
      stats.errors++;
    } else stats.queued = data?.length ?? 0; // inkl. bereits eingereihter
  } else {
    const { data, error } = await supabase.rpc("queue_birthday_notifications", {
      p_date: today,
      p_scheduled_for: scheduledFor,
    });
    if (error) {
      console.error("Geburtstags-Nachrichten konnten nicht eingereiht werden:", error);
      stats.errors++;
    } else stats.queued = Number(data ?? 0);
  }

  // 3. Sperren freigeben, Fehlversuche wiederholen, erschöpfte Jobs abschließen
  if (!dryRun) {
    const steps = [
      supabase.from("birthday_notifications")
        .update({ status: "pending", locked_until: null })
        .eq("occurrence_date", today).eq("status", "processing")
        .lt("locked_until", nowIso).lt("attempts", MAX_ATTEMPTS),
      supabase.from("birthday_notifications")
        .update({ status: "pending", locked_until: null })
        .eq("occurrence_date", today).eq("status", "failed")
        .lt("locked_until", nowIso).lt("attempts", MAX_ATTEMPTS),
      supabase.from("birthday_notifications")
        .update({ status: "failed", locked_until: null })
        .eq("occurrence_date", today).in("status", ["pending", "processing"])
        .gte("attempts", MAX_ATTEMPTS)
        .or(`locked_until.is.null,locked_until.lt.${nowIso}`),
    ];
    for (const step of steps) {
      const { error } = await step;
      if (error) {
        console.error("Geburtstags-Warteschlange konnte nicht aufgeräumt werden:", error);
        stats.errors++;
      }
    }
  }

  // 4. Fällige Jobs laden und reservieren (nur wenn noch "pending")
  const { data: jobs, error: jobsError } = await supabase
    .from("birthday_notifications")
    .select("id, birthday_id, user_id, endpoint, attempts")
    .eq("occurrence_date", today)
    .eq("status", "pending")
    .lte("scheduled_for", nowIso)
    .lt("attempts", MAX_ATTEMPTS)
    .order("id", { ascending: true })
    .limit(JOB_LIMIT);
  if (jobsError) {
    console.error("Geburtstags-Jobs konnten nicht geladen werden:", jobsError);
    stats.errors++;
    return stats;
  }

  const claimed: BirthdayJob[] = [];
  if (dryRun) claimed.push(...((jobs ?? []) as BirthdayJob[]));
  for (const job of dryRun ? [] : (jobs ?? []) as BirthdayJob[]) {
    const { data, error } = await supabase
      .from("birthday_notifications")
      .update({
        status: "processing",
        attempts: job.attempts + 1,
        locked_until: new Date(Date.now() + LOCK_MINUTES * 60_000).toISOString(),
      })
      .eq("id", job.id)
      .eq("status", "pending")
      .select("id")
      .maybeSingle();
    if (error) {
      console.error(`Geburtstags-Job ${job.id} konnte nicht reserviert werden:`, error);
      stats.errors++;
      continue;
    }
    if (data) claimed.push(job);
  }
  stats.processed = claimed.length;
  if (claimed.length === 0) return stats;

  // 5. Frisch prüfen: Geburtstag noch heute, Mitglied, Gerät noch dieser Person,
  //    Einstellung an. Sonst wird der Job abgebrochen.
  const { data: recipients, error: recError } = await supabase.rpc(
    "birthday_push_recipients",
    { p_date: today },
  );
  if (recError) {
    // nichts senden statt falsch senden; Sperre läuft ab, nächster Lauf versucht es erneut
    console.error("Geburtstags-Empfänger konnten nicht geprüft werden:", recError);
    stats.errors++;
    return stats;
  }
  const valid = new Map<string, { first_name: string; last_name: string | null }>();
  for (const r of recipients ?? []) {
    valid.set(`${r.birthday_id}|${r.user_id}|${r.endpoint}`, r);
  }

  const endpoints = [...new Set(claimed.map((j) => j.endpoint))];
  const subsByKey = new Map<string, unknown>();
  const { data: subs, error: subsError } = await supabase
    .from("push_subscriptions")
    .select("endpoint, user_id, subscription")
    .in("endpoint", endpoints);
  if (subsError) {
    console.error("Abonnements für Geburtstage konnten nicht geladen werden:", subsError);
    stats.errors++;
    return stats;
  }
  for (const s of subs ?? []) subsByKey.set(`${s.endpoint}|${s.user_id}`, s.subscription);

  if (dryRun) {
    stats.plan = claimed.map((job) => {
      const ok = valid.has(`${job.birthday_id}|${job.user_id}|${job.endpoint}`);
      if (!ok) return { job: job.id, action: "cancel (nicht mehr berechtigt/aktiv)" };
      if (!subsByKey.has(`${job.endpoint}|${job.user_id}`)) {
        return { job: job.id, action: "cancel (Abo nicht gefunden)" };
      }
      return { job: job.id, action: "send" };
    });
    return stats;
  }

  // 6. Versand
  const ttl = Math.max(
    60,
    Math.min(86400, Math.floor((berlinToUtc(nextDay(today), 0).getTime() - Date.now()) / 1000)),
  );

  await runPool(claimed, SEND_CONCURRENCY, async (job) => {
    try {
      const person = valid.get(`${job.birthday_id}|${job.user_id}|${job.endpoint}`);
      const subscription = subsByKey.get(`${job.endpoint}|${job.user_id}`);
      if (!person || !subscription) {
        const reason = !person
          ? "Nicht mehr berechtigt: Geburtstag geändert/gelöscht, Benachrichtigung aus oder Gerät abgemeldet."
          : "Push-Abonnement nicht gefunden.";
        if (await setBirthdayJob(job.id, { status: "cancelled", last_error: reason, locked_until: null })) {
          stats.cancelled++;
        }
        return;
      }

      const subscriber = appServer.subscribe(subscription as PushSubscription);
      const message = {
        title: "Familienkalender",
        body: birthdayBody(person.first_name, person.last_name),
        url: "./#geburtstage",
        tag: `birthday-${job.birthday_id}-${today}`,
        birthdayId: job.birthday_id,
      };

      await withTimeout(
        subscriber.pushTextMessage(JSON.stringify(message), {
          urgency: webpush.Urgency.Normal,
          ttl,
        }),
        PUSH_TIMEOUT_MS,
      );

      const ok = await setBirthdayJob(job.id, {
        status: "sent",
        sent_at: new Date().toISOString(),
        locked_until: null,
        last_error: null,
      });
      if (!ok) throw new Error("Versand erfolgt, Status 'sent' nicht gespeichert");
      stats.sent++;
    } catch (error) {
      const errorMessage = String(error).slice(0, 1000);
      console.error(`Geburtstags-Push für Job ${job.id} fehlgeschlagen:`, error);
      const isGone = error instanceof webpush.PushMessageError && error.isGone();

      if (isGone) {
        const { error: pendingError } = await supabase
          .from("birthday_notifications")
          .update({ status: "failed", last_error: "Push-Abonnement ist abgelaufen.", locked_until: null })
          .eq("endpoint", job.endpoint)
          .eq("status", "pending");
        if (pendingError) console.error("Weitere Geburtstags-Jobs des Abos konnten nicht beendet werden:", pendingError);
        const { error: deleteError } = await supabase
          .from("push_subscriptions")
          .delete()
          .eq("endpoint", job.endpoint);
        if (deleteError) console.error("Abgelaufenes Abo konnte nicht gelöscht werden:", deleteError);
      }

      await setBirthdayJob(job.id, {
        status: "failed",
        last_error: errorMessage,
        locked_until: isGone ? null : new Date(Date.now() + LOCK_MINUTES * 60_000).toISOString(),
      });
      stats.failed++;
    }
  });

  return stats;
}

async function runBirthdays(
  appServer: webpush.ApplicationServer,
  dryRun: boolean,
  nowMs: number,
): Promise<BirthdayStats | { error: string }> {
  try {
    return await processBirthdays(appServer, dryRun, nowMs);
  } catch (error) {
    console.error("Geburtstags-Teil fehlgeschlagen:", error);
    return { error: String(error).slice(0, 300) };
  }
}

type Job = {
  id: number;
  event_id: string;
  user_id: string;
  endpoint: string | null;
  attempts: number;
  scheduled_for: string;
};

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return Response.json({ error: "Method not allowed" }, { status: 405 });
  }

  if (!CRON_SECRET || !safeEqual(req.headers.get("x-cron-secret") ?? "", CRON_SECRET)) {
    return Response.json({ error: "Unauthorized" }, { status: 401 });
  }

  // NEU v4: Probelauf ohne jede Schreiboperation und ohne Versand.
  // Aufruf mit Header "x-dry-run: 1" – liefert nur, was getan WÜRDE (IDs, keine Inhalte).
  const dryRun = req.headers.get("x-dry-run") === "1";

  // NEU v5: Testzeitpunkt nur für den Geburtstags-Teil und nur mit ALLOW_TIME_OVERRIDE=1
  const testNow = ALLOW_TIME_OVERRIDE ? Date.parse(req.headers.get("x-test-now") ?? "") : NaN;
  const birthdayNowMs = Number.isFinite(testNow) ? testNow : Date.now();

  try {
    const vapidKeys = await webpush.importVapidKeys(getVapidKeys());
    const appServer = await webpush.ApplicationServer.new({
      contactInformation: CONTACT_EMAIL,
      vapidKeys,
    });

    const nowMs = Date.now();
    const nowIso = new Date(nowMs).toISOString();
    const catchupIso = new Date(nowMs - CATCHUP_HOURS * 3_600_000).toISOString();
    const futureIso = new Date(nowMs + LOOKAHEAD_DAYS * 86_400_000).toISOString();

    // 1. Abgelaufene Sperren freigeben – nur wenn noch Versuche übrig sind
    if (!dryRun) {
      const { error } = await supabase
        .from("push_notification_log")
        .update({ status: "pending", locked_until: null })
        .eq("status", "processing")
        .lt("locked_until", nowIso)
        .lt("attempts", MAX_ATTEMPTS);
      if (error) console.error("Fehler beim Freigeben gesperrter Jobs:", error);
    }

    // 2. NEU v4: Jobs ohne verbleibende Versuche endgültig auf "failed" setzen
    //    (bisher blieben sie dauerhaft auf "pending"/"processing" liegen)
    if (!dryRun) {
      const { error } = await supabase
        .from("push_notification_log")
        .update({ status: "failed", locked_until: null })
        .in("status", ["pending", "processing"])
        .gte("attempts", MAX_ATTEMPTS)
        .or(`locked_until.is.null,locked_until.lt.${nowIso}`);
      if (error) console.error("Fehler beim Abschließen erschöpfter Jobs:", error);
    }

    // 3. Fehlgeschlagene Jobs nach Wartezeit erneut freigeben (wie v3)
    if (!dryRun) {
      const { error } = await supabase
        .from("push_notification_log")
        .update({ status: "pending", locked_until: null })
        .eq("status", "failed")
        .lt("locked_until", nowIso)
        .lt("attempts", MAX_ATTEMPTS);
      if (error) console.error("Fehler beim Zurücksetzen fehlgeschlagener Jobs:", error);
    }

    // 4. Termine mit fälliger Erinnerung bestimmen (Logik wie v3)
    const { data: events, error: eventError } = await supabase
      .from("calendar_events")
      .select("id, family_id, starts_at, reminder_minutes")
      .not("reminder_minutes", "is", null)
      .gte("starts_at", catchupIso)
      .lte("starts_at", futureIso);
    if (eventError) throw eventError;

    const dueEvents: { id: string; family_id: string; scheduledFor: string }[] = [];
    for (const event of events ?? []) {
      const minutes = Number(event.reminder_minutes);
      if (!ALLOWED_REMINDERS.includes(minutes)) continue;
      const startsAt = new Date(event.starts_at).getTime();
      if (startsAt <= Date.now()) continue;
      const scheduledFor = new Date(startsAt - minutes * 60_000);
      if (scheduledFor.getTime() > Date.now() || scheduledFor.toISOString() < catchupIso) continue;
      dueEvents.push({
        id: event.id,
        family_id: event.family_id,
        scheduledFor: scheduledFor.toISOString(),
      });
    }

    // 5. NEU v4: Abos aller betroffenen Familien mit EINER Abfrage laden
    //    und alle Jobs mit EINEM Upsert einreihen (statt je Termin und Gerät)
    let queued = 0;
    let queueErrors = 0;
    if (dueEvents.length > 0) {
      const familyIds = [...new Set(dueEvents.map((e) => e.family_id))];
      const { data: subs, error: subError } = await supabase
        .from("push_subscriptions")
        .select("endpoint, user_id, family_id")
        .in("family_id", familyIds);

      if (subError) {
        console.error("Abonnements konnten nicht geladen werden:", subError);
        queueErrors += dueEvents.length;
      } else {
        const rows = dueEvents.flatMap((e) =>
          (subs ?? [])
            .filter((s) => s.family_id === e.family_id)
            .map((s) => ({
              event_id: e.id,
              user_id: s.user_id,
              endpoint: s.endpoint,
              scheduled_for: e.scheduledFor,
              status: "pending",
              attempts: 0,
            }))
        );
        if (dryRun) {
          queued = rows.length; // im Probelauf: Anzahl, die eingereiht WÜRDE (inkl. bereits vorhandener)
        } else if (rows.length > 0) {
          const { data: inserted, error: insertError } = await supabase
            .from("push_notification_log")
            .upsert(rows, {
              onConflict: "event_id,user_id,scheduled_for,endpoint",
              ignoreDuplicates: true,
            })
            .select("id");
          if (insertError) {
            console.error("Erinnerungen konnten nicht eingereiht werden:", insertError);
            queueErrors += rows.length;
          } else {
            queued = inserted?.length ?? 0;
          }
        }
      }
    }

    // 6. Fällige Jobs laden (wie v3)
    const { data: jobs, error: jobsError } = await supabase
      .from("push_notification_log")
      .select("id, event_id, user_id, endpoint, attempts, scheduled_for")
      .eq("status", "pending")
      .lte("scheduled_for", new Date().toISOString())
      .lt("attempts", MAX_ATTEMPTS)
      .order("scheduled_for", { ascending: true })
      .limit(JOB_LIMIT);
    if (jobsError) throw jobsError;

    // 7. Jobs reservieren (wie v3: nur wenn noch "pending" -> keine Doppelsendung)
    const claimed: Job[] = [];
    if (dryRun) claimed.push(...((jobs ?? []) as Job[]));
    for (const job of dryRun ? [] : (jobs ?? []) as Job[]) {
      const { data, error } = await supabase
        .from("push_notification_log")
        .update({
          status: "processing",
          attempts: job.attempts + 1,
          locked_until: new Date(Date.now() + LOCK_MINUTES * 60_000).toISOString(),
        })
        .eq("id", job.id)
        .eq("status", "pending")
        .select("id")
        .maybeSingle();
      if (error) {
        console.error(`Job ${job.id} konnte nicht reserviert werden:`, error);
        continue;
      }
      if (data) claimed.push(job);
    }

    // 8. NEU v4: aktuelle Termine und Abos der reservierten Jobs gesammelt laden
    //    (nach der Reservierung, also mit aktuellem Stand)
    const eventsById = new Map<
      string,
      { title: string; starts_at: string; reminder_minutes: number | null }
    >();
    const subsByKey = new Map<string, unknown>();
    if (claimed.length > 0) {
      const eventIds = [...new Set(claimed.map((j) => j.event_id))];
      const { data: evs, error: evErr } = await supabase
        .from("calendar_events")
        .select("id, title, starts_at, reminder_minutes")
        .in("id", eventIds);
      if (evErr) throw evErr;
      for (const e of evs ?? []) eventsById.set(e.id, e);

      const endpoints = [
        ...new Set(claimed.map((j) => j.endpoint).filter((e): e is string => !!e)),
      ];
      if (endpoints.length > 0) {
        const { data: ss, error: ssErr } = await supabase
          .from("push_subscriptions")
          .select("endpoint, user_id, subscription")
          .in("endpoint", endpoints);
        if (ssErr) throw ssErr;
        for (const s of ss ?? []) subsByKey.set(`${s.endpoint}|${s.user_id}`, s.subscription);
      }
    }

    let sent = 0;
    let failed = 0;
    let cancelled = 0;

    // NEU v4: Probelauf – Entscheidungen auflisten, nichts senden, nichts schreiben
    if (dryRun) {
      const plan = claimed.map((job) => {
        const event = eventsById.get(job.event_id);
        if (!event) return { job: job.id, action: "cancel (Termin gelöscht)" };
        const startsAt = new Date(event.starts_at);
        const rm = Number(event.reminder_minutes);
        const expected = new Date(startsAt.getTime() - rm * 60_000).toISOString();
        if (
          event.reminder_minutes == null || !ALLOWED_REMINDERS.includes(rm) ||
          new Date(job.scheduled_for).toISOString() !== expected ||
          startsAt.getTime() <= Date.now()
        ) return { job: job.id, action: "cancel (Termin geändert/begonnen)" };
        if (!subsByKey.has(`${job.endpoint}|${job.user_id}`)) {
          return { job: job.id, action: "fail (Abo nicht gefunden)" };
        }
        return { job: job.id, action: "send" };
      });
      // NEU v5: Geburtstage im Probelauf (schreibt nichts, sendet nichts)
      const birthdays = await runBirthdays(appServer, true, birthdayNowMs);
      return Response.json({ ok: true, dryRun: true, dueEvents: dueEvents.length, wouldQueue: queued, dueJobs: claimed.length, plan, birthdays });
    }

    // 9. Versand mit begrenzter Parallelität und Zeitlimit
    await runPool(claimed, SEND_CONCURRENCY, async (job) => {
      try {
        const event = eventsById.get(job.event_id);
        if (!event) {
          if (await setJob(job.id, { status: "cancelled", locked_until: null })) cancelled++;
          return;
        }

        const startsAt = new Date(event.starts_at);
        const reminderMinutes = Number(event.reminder_minutes);
        const expected = new Date(startsAt.getTime() - reminderMinutes * 60_000).toISOString();
        const actual = new Date(job.scheduled_for).toISOString();

        if (
          event.reminder_minutes == null ||
          !ALLOWED_REMINDERS.includes(reminderMinutes) ||
          actual !== expected ||
          startsAt.getTime() <= Date.now()
        ) {
          if (await setJob(job.id, { status: "cancelled", locked_until: null })) cancelled++;
          return;
        }

        const subscription = subsByKey.get(`${job.endpoint}|${job.user_id}`);
        if (!subscription) {
          await setJob(job.id, {
            status: "failed",
            last_error: "Push-Abonnement nicht gefunden.",
            locked_until: null,
          });
          failed++;
          return;
        }

        const subscriber = appServer.subscribe(subscription as PushSubscription);
        const secondsUntilStart = Math.floor((startsAt.getTime() - Date.now()) / 1000);
        const ttl = Math.max(60, Math.min(86400, secondsUntilStart));

        const message = {
          title: "Familienkalender",
          body: reminderBody(event.title, startsAt),
          url: "/",
          eventId: job.event_id,
        };

        await withTimeout(
          subscriber.pushTextMessage(JSON.stringify(message), {
            urgency: webpush.Urgency.High,
            ttl,
          }),
          PUSH_TIMEOUT_MS,
        );

        const ok = await setJob(job.id, {
          status: "sent",
          sent_at: new Date().toISOString(),
          locked_until: null,
          last_error: null,
        });
        if (!ok) throw new Error("Versand erfolgt, Status 'sent' nicht gespeichert");
        sent++;
      } catch (error) {
        const errorMessage = String(error).slice(0, 1000);
        console.error(`Push-Versand für Job ${job.id} fehlgeschlagen:`, error);

        const isGone = error instanceof webpush.PushMessageError && error.isGone();

        if (isGone && job.endpoint) {
          const { error: pendingError } = await supabase
            .from("push_notification_log")
            .update({
              status: "failed",
              last_error: "Push-Abonnement ist abgelaufen.",
              locked_until: null,
            })
            .eq("endpoint", job.endpoint)
            .eq("status", "pending");
          if (pendingError) {
            console.error("Weitere Jobs für abgelaufenes Abo konnten nicht beendet werden:", pendingError);
          }

          const { error: deleteError } = await supabase
            .from("push_subscriptions")
            .delete()
            .eq("endpoint", job.endpoint);
          if (deleteError) {
            console.error("Abgelaufenes Abo konnte nicht gelöscht werden:", deleteError);
          }
        }

        await setJob(job.id, {
          status: "failed",
          last_error: errorMessage,
          locked_until: isGone ? null : new Date(Date.now() + LOCK_MINUTES * 60_000).toISOString(),
        });
        failed++;
      }
    });

    // NEU v5: Geburtstage nach den Termin-Erinnerungen
    const birthdays = await runBirthdays(appServer, false, birthdayNowMs);

    return Response.json({
      ok: true,
      queued,
      queueErrors,
      processed: claimed.length,
      sent,
      failed,
      cancelled,
      birthdays,
    });
  } catch (error) {
    console.error("swift-handler error:", error);
    return Response.json({ error: String(error) }, { status: 500 });
  }
});
