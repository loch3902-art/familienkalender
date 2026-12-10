// =====================================================================
// Kalenderregeln: Kalenderwochen (ISO 8601), Feiertage Baden-Württemberg,
// schulfreie kirchliche Tage, Schulferien-Abfrage.
//
// Alles wird im Gerät berechnet. Keine Datenbank, keine externe API.
// Datumswerte sind Texte im Format JJJJ-MM-TT (wie localDate in index.html).
// Gerechnet wird in UTC, damit Sommer-/Winterzeit nichts verschiebt.
// =====================================================================
import { SCHULFERIEN_BW } from './schulferien-bw.js';

const DAY_MS = 86400000;

function toUtc(date) {
  return Date.UTC(+date.slice(0, 4), +date.slice(5, 7) - 1, +date.slice(8, 10));
}
function fromUtc(ms) {
  const d = new Date(ms);
  return `${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}-${String(d.getUTCDate()).padStart(2, '0')}`;
}
function shift(date, days) {
  return fromUtc(toUtc(date) + days * DAY_MS);
}

// ---------------------------------------------------------------------
// Kalenderwoche nach ISO 8601
// Woche beginnt Montag; KW 1 ist die Woche mit dem ersten Donnerstag des Jahres.
// Liefert { week, year } – year ist das KW-Jahr (z. B. 03.01.2027 -> KW 53 / 2026).
// ---------------------------------------------------------------------
export function isoWeek(date) {
  const ms = toUtc(date);
  const weekday = (new Date(ms).getUTCDay() + 6) % 7;          // Mo=0 … So=6
  const thursday = ms + (3 - weekday) * DAY_MS;                 // Donnerstag derselben Woche
  const year = new Date(thursday).getUTCFullYear();
  const week = Math.floor((thursday - Date.UTC(year, 0, 1)) / (7 * DAY_MS)) + 1;
  return { week, year };
}

// ---------------------------------------------------------------------
// Ostersonntag (gregorianisch, anonyme Gauß-Formel nach Meeus/Jones/Butcher)
// ---------------------------------------------------------------------
export function easterSunday(year) {
  const a = year % 19, b = Math.floor(year / 100), c = year % 100;
  const d = Math.floor(b / 4), e = b % 4, f = Math.floor((b + 8) / 25);
  const g = Math.floor((b - f + 1) / 3), h = (19 * a + b - d - g + 15) % 30;
  const i = Math.floor(c / 4), k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7;
  const m = Math.floor((a + 11 * h + 22 * l) / 451);
  const month = Math.floor((h + l - 7 * m + 114) / 31), day = ((h + l - 7 * m + 114) % 31) + 1;
  return `${year}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
}

// ---------------------------------------------------------------------
// Gesetzliche Feiertage Baden-Württemberg (12) + schulfreie kirchliche Tage (2)
// type: 'feiertag' = gesetzlicher Feiertag, 'schulfrei' = nur schulfrei, kein Feiertag
// ---------------------------------------------------------------------
// Liste aller 14 Tage eines Jahres (12 Feiertage + 2 schulfreie Tage)
export function holidayListBW(year) {
  const easter = easterSunday(year);
  const fixed = (mm, dd) => `${year}-${mm}-${dd}`;
  const list = [
    { date: fixed('01', '01'), name: 'Neujahr', type: 'feiertag' },
    { date: fixed('01', '06'), name: 'Heilige Drei Könige', type: 'feiertag' },
    { date: shift(easter, -3), name: 'Gründonnerstag', type: 'schulfrei' },
    { date: shift(easter, -2), name: 'Karfreitag', type: 'feiertag' },
    { date: shift(easter, 1), name: 'Ostermontag', type: 'feiertag' },
    { date: fixed('05', '01'), name: 'Tag der Arbeit', type: 'feiertag' },
    { date: shift(easter, 39), name: 'Christi Himmelfahrt', type: 'feiertag' },
    { date: shift(easter, 50), name: 'Pfingstmontag', type: 'feiertag' },
    { date: shift(easter, 60), name: 'Fronleichnam', type: 'feiertag' },
    { date: fixed('10', '03'), name: 'Tag der Deutschen Einheit', type: 'feiertag' },
    { date: fixed('10', '31'), name: 'Reformationsfest', type: 'schulfrei' },
    { date: fixed('11', '01'), name: 'Allerheiligen', type: 'feiertag' },
    { date: fixed('12', '25'), name: '1. Weihnachtsfeiertag', type: 'feiertag' },
    { date: fixed('12', '26'), name: '2. Weihnachtsfeiertag', type: 'feiertag' },
  ];
  return list;
}

// Nach Datum: { date, name, type }. Fallen zwei Feiertage auf einen Tag
// (z. B. 01.05.2008 Tag der Arbeit und Christi Himmelfahrt), werden die Namen
// verbunden. Fällt ein schulfreier Tag auf einen Feiertag, gewinnt der Feiertag.
const yearCache = new Map();
export function holidaysBW(year) {
  if (yearCache.has(year)) return yearCache.get(year);
  const map = new Map();
  for (const h of holidayListBW(year)) {
    const old = map.get(h.date);
    if (!old || (old.type === 'schulfrei' && h.type === 'feiertag')) map.set(h.date, { ...h });
    else if (h.type === old.type) old.name += ' und ' + h.name;
  }
  yearCache.set(year, map);
  return map;
}

export function holidayOn(date) {
  return holidaysBW(+date.slice(0, 4)).get(date) || null;
}

// ---------------------------------------------------------------------
// Schulferien Baden-Württemberg (aus schulferien-bw.js)
// ---------------------------------------------------------------------
export function vacationOn(date) {
  for (const f of SCHULFERIEN_BW) {
    if (date >= f.start && date <= f.end) return f;
  }
  return null;
}

// Zeitraum, für den offizielle Ferientermine vorliegen
export const FERIEN_ABDECKUNG = {
  von: SCHULFERIEN_BW.reduce((m, f) => (f.start < m ? f.start : m), '9999-12-31'),
  bis: SCHULFERIEN_BW.reduce((m, f) => (f.end > m ? f.end : m), '0000-01-01'),
};
