// Tests für js/kalender-regeln.js und js/schulferien-bw.js
// Ausführen:  node tests/kalender-regeln.test.mjs
import { isoWeek, easterSunday, holidaysBW, holidayListBW, holidayOn, vacationOn, FERIEN_ABDECKUNG } from '../js/kalender-regeln.js';
import { SCHULFERIEN_BW } from '../js/schulferien-bw.js';

let failed = 0, passed = 0;
function eq(actual, expected, label) {
  const a = JSON.stringify(actual), e = JSON.stringify(expected);
  if (a === e) passed++; else { failed++; console.error(`FEHLER ${label}: erwartet ${e}, erhalten ${a}`); }
}
const addDays = (d, n) => { const t = new Date(d + 'T00:00:00Z'); t.setUTCDate(t.getUTCDate() + n); return t.toISOString().slice(0, 10); };
const weekday = d => (new Date(d + 'T00:00:00Z').getUTCDay() + 6) % 7; // Mo=0

// --- Ostern: bekannte Daten ---------------------------------------------
const OSTERN = { 1990:'1990-04-15', 2000:'2000-04-23', 2008:'2008-03-23', 2011:'2011-04-24', 2019:'2019-04-21',
  2024:'2024-03-31', 2025:'2025-04-20', 2026:'2026-04-05', 2027:'2027-03-28', 2028:'2028-04-16',
  2029:'2029-04-01', 2030:'2030-04-21', 2038:'2038-04-25', 2049:'2049-04-18', 2285:'2285-03-22' };
for (const [y, d] of Object.entries(OSTERN)) eq(easterSunday(+y), d, `Ostern ${y}`);
for (let y = 1900; y <= 2200; y++) {
  const e = easterSunday(y);
  if (weekday(e) !== 6 || e < `${y}-03-22` || e > `${y}-04-25`) { failed++; console.error(`FEHLER Ostern ${y}: ${e}`); } else passed++;
}

// --- Feiertage BW ------------------------------------------------------
const FEIERTAGE = {
  2026: ['01-01','01-06','04-03','04-06','05-01','05-14','05-25','06-04','10-03','11-01','12-25','12-26'],
  2027: ['01-01','01-06','03-26','03-29','05-01','05-06','05-17','05-27','10-03','11-01','12-25','12-26'],
  2028: ['01-01','01-06','04-14','04-17','05-01','05-25','06-05','06-15','10-03','11-01','12-25','12-26'],
};
for (const [y, days] of Object.entries(FEIERTAGE)) {
  const legal = holidayListBW(+y).filter(h => h.type === 'feiertag').map(h => h.date.slice(5)).sort();
  eq(legal, days, `12 Feiertage ${y}`);
}
eq(holidayOn('2026-12-25')?.name, '1. Weihnachtsfeiertag', 'Name 25.12.');
eq(holidayOn('2027-01-01')?.name, 'Neujahr', 'Jahreswechsel Neujahr');
eq(holidayOn('2008-05-01')?.name, 'Tag der Arbeit und Christi Himmelfahrt', 'Zwei Feiertage am selben Tag (2008)');
eq(holidayOn('2026-12-31'), null, 'Silvester kein Feiertag');
eq(holidayOn('2026-04-05'), null, 'Ostersonntag nicht markiert');
eq(holidayOn('2026-05-24'), null, 'Pfingstsonntag nicht markiert');
// schulfreie Tage, nie als Feiertag
eq(holidayOn('2027-03-25'), { date: '2027-03-25', name: 'Gründonnerstag', type: 'schulfrei' }, 'Gründonnerstag 2027 (KM-Fußnote)');
eq(holidayOn('2028-04-13')?.type, 'schulfrei', 'Gründonnerstag 2028 (KM-Fußnote)');
eq(holidayOn('2026-10-31'), { date: '2026-10-31', name: 'Reformationsfest', type: 'schulfrei' }, 'Reformationsfest');
for (let y = 1990; y <= 2100; y++) eq(holidayListBW(y).filter(h => h.type === 'feiertag').length, 12, `Anzahl Feiertage ${y}`);

// --- Kalenderwochen ISO 8601 -------------------------------------------
const KW = [
  ['2026-12-28', 53, 2026], ['2027-01-03', 53, 2026], ['2027-01-04', 1, 2027], ['2026-12-27', 52, 2026],
  ['2024-12-30', 1, 2025], ['2025-01-01', 1, 2025], ['2021-01-03', 53, 2020], ['2021-01-04', 1, 2021],
  ['2027-12-31', 52, 2027], ['2028-01-02', 52, 2027], ['2028-01-03', 1, 2028], ['2026-12-10', 50, 2026],
  ['2032-12-31', 53, 2032], ['2026-01-01', 1, 2026], ['2008-12-29', 1, 2009], ['2010-01-03', 53, 2009],
];
for (const [d, w, y] of KW) eq(isoWeek(d), { week: w, year: y }, `KW ${d}`);
// Eigenschaften über 1990–2060: Montag beginnt neue Woche, sonst gleiche KW;
// höchste KW eines Jahres ist die KW des 28.12. (52 oder 53)
let d = '1990-01-01', prev = isoWeek(d);
while (d < '2060-12-31') {
  const next = addDays(d, 1), cur = isoWeek(next);
  if (weekday(next) === 0) {
    const ok = (cur.year === prev.year && cur.week === prev.week + 1) ||
               (cur.year === prev.year + 1 && cur.week === 1 && prev.week === isoWeek(`${prev.year}-12-28`).week);
    if (!ok) { failed++; console.error(`FEHLER KW-Wechsel ${next}`, prev, cur); } else passed++;
  } else if (cur.week !== prev.week || cur.year !== prev.year) { failed++; console.error(`FEHLER KW innerhalb der Woche ${next}`); }
  d = next; prev = cur;
}
const years53 = []; for (let y = 2020; y <= 2040; y++) if (isoWeek(`${y}-12-28`).week === 53) years53.push(y);
eq(years53, [2020, 2026, 2032, 2037], 'Jahre mit 53 KW');

// --- Schulferien -------------------------------------------------------
for (const f of SCHULFERIEN_BW) {
  eq(f.start <= f.end, true, `Start vor Ende ${f.art} ${f.start}`);
  eq(['Herbstferien','Weihnachtsferien','Osterferien','Pfingstferien','Sommerferien'].includes(f.art), true, `Ferienart ${f.art}`);
  eq(f.quelle.startsWith('https://km.baden-wuerttemberg.de/'), true, 'Quelle KM BW');
  eq(f.bundesland, 'BW', 'Bundesland');
}
const sorted = [...SCHULFERIEN_BW].sort((a, b) => a.start.localeCompare(b.start));
for (let i = 1; i < sorted.length; i++) eq(sorted[i].start > sorted[i - 1].end, true, `keine Überlappung ${sorted[i].start}`);
eq(vacationOn('2026-12-22'), null, 'Tag vor Weihnachtsferien');
eq(vacationOn('2026-12-23')?.art, 'Weihnachtsferien', 'Beginn Weihnachtsferien');
eq(vacationOn('2027-01-01')?.art, 'Weihnachtsferien', 'Weihnachtsferien über Jahreswechsel');
eq(vacationOn('2027-01-09')?.art, 'Weihnachtsferien', 'Ende Weihnachtsferien');
eq(vacationOn('2027-01-10'), null, 'Tag nach Weihnachtsferien');
eq(vacationOn('2027-07-29')?.art, 'Sommerferien', 'Beginn Sommer 2027');
eq(vacationOn('2027-09-11')?.art, 'Sommerferien', 'Ende Sommer 2027');
eq(vacationOn('2027-03-26')?.art, undefined, 'Karfreitag 2027 liegt vor den Osterferien');
eq(holidayOn('2026-12-25')?.type, 'feiertag', 'Feiertag in den Ferien bleibt Feiertag');
eq(FERIEN_ABDECKUNG, { von: '2026-07-30', bis: '2030-09-07' }, 'Abdeckung');

console.log(`${passed} bestanden, ${failed} fehlgeschlagen`);
if (failed) process.exit(1);
