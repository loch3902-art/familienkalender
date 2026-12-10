// =====================================================================
// Schulferien Baden-Württemberg
//
// Quelle: Ministerium für Kultus, Jugend und Sport Baden-Württemberg
//         https://km.baden-wuerttemberg.de/de/service/ferien
// Stand:  abgerufen am 10.12.2026 (die Seite nennt kein eigenes Datum,
//         alle Angaben dort "ohne Gewähr")
//
// start = erster Ferientag, end = letzter Ferientag (jeweils einschließlich).
// Nur landesweit gültige Ferien. Bewegliche Ferientage und Fasnachtsferien
// legt jede Schule selbst fest; sie stehen hier bewusst NICHT.
//
// Neue Termine eintragen: siehe docs/kalender-regeln.md
// =====================================================================
export const SCHULFERIEN_QUELLE = 'https://km.baden-wuerttemberg.de/de/service/ferien';
export const SCHULFERIEN_STAND = '2026-12-10';

const Q = SCHULFERIEN_QUELLE, S = SCHULFERIEN_STAND, BL = 'BW';

export const SCHULFERIEN_BW = [
  // Schuljahr 2025/26 (nur die Sommerferien stehen noch auf der KM-Seite)
  { schuljahr: '2025/26', art: 'Sommerferien',     start: '2026-07-30', end: '2026-09-12', bundesland: BL, quelle: Q, stand: S },
  // Schuljahr 2026/27
  { schuljahr: '2026/27', art: 'Herbstferien',     start: '2026-10-26', end: '2026-10-30', bundesland: BL, quelle: Q, stand: S },
  { schuljahr: '2026/27', art: 'Weihnachtsferien', start: '2026-12-23', end: '2027-01-09', bundesland: BL, quelle: Q, stand: S },
  { schuljahr: '2026/27', art: 'Osterferien',      start: '2027-03-30', end: '2027-04-03', bundesland: BL, quelle: Q, stand: S },
  { schuljahr: '2026/27', art: 'Pfingstferien',    start: '2027-05-18', end: '2027-05-29', bundesland: BL, quelle: Q, stand: S },
  { schuljahr: '2026/27', art: 'Sommerferien',     start: '2027-07-29', end: '2027-09-11', bundesland: BL, quelle: Q, stand: S },
  // Schuljahr 2027/28
  { schuljahr: '2027/28', art: 'Herbstferien',     start: '2027-11-02', end: '2027-11-06', bundesland: BL, quelle: Q, stand: S },
  { schuljahr: '2027/28', art: 'Weihnachtsferien', start: '2027-12-23', end: '2028-01-08', bundesland: BL, quelle: Q, stand: S },
  { schuljahr: '2027/28', art: 'Osterferien',      start: '2028-04-18', end: '2028-04-22', bundesland: BL, quelle: Q, stand: S },
  { schuljahr: '2027/28', art: 'Pfingstferien',    start: '2028-06-06', end: '2028-06-17', bundesland: BL, quelle: Q, stand: S },
  { schuljahr: '2027/28', art: 'Sommerferien',     start: '2028-07-27', end: '2028-09-09', bundesland: BL, quelle: Q, stand: S },
  // Schuljahr 2028/29
  { schuljahr: '2028/29', art: 'Herbstferien',     start: '2028-10-30', end: '2028-11-03', bundesland: BL, quelle: Q, stand: S },
  { schuljahr: '2028/29', art: 'Weihnachtsferien', start: '2028-12-23', end: '2029-01-05', bundesland: BL, quelle: Q, stand: S },
  { schuljahr: '2028/29', art: 'Osterferien',      start: '2029-03-26', end: '2029-04-07', bundesland: BL, quelle: Q, stand: S },
  { schuljahr: '2028/29', art: 'Pfingstferien',    start: '2029-05-22', end: '2029-06-01', bundesland: BL, quelle: Q, stand: S },
  { schuljahr: '2028/29', art: 'Sommerferien',     start: '2029-07-26', end: '2029-09-08', bundesland: BL, quelle: Q, stand: S },
  // Schuljahr 2029/30
  { schuljahr: '2029/30', art: 'Herbstferien',     start: '2029-10-29', end: '2029-11-02', bundesland: BL, quelle: Q, stand: S },
  { schuljahr: '2029/30', art: 'Weihnachtsferien', start: '2029-12-22', end: '2030-01-05', bundesland: BL, quelle: Q, stand: S },
  { schuljahr: '2029/30', art: 'Osterferien',      start: '2030-04-15', end: '2030-04-26', bundesland: BL, quelle: Q, stand: S },
  { schuljahr: '2029/30', art: 'Pfingstferien',    start: '2030-06-11', end: '2030-06-21', bundesland: BL, quelle: Q, stand: S },
  { schuljahr: '2029/30', art: 'Sommerferien',     start: '2030-07-25', end: '2030-09-07', bundesland: BL, quelle: Q, stand: S },
];
