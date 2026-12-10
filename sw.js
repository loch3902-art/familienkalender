
const CACHE = 'familienkalender-shell-v8';
// Versionierte Bibliotheken (z. B. supabase-js von jsDelivr) ändern sich nie –
// eigener Cache, damit sie beim Versionswechsel der App nicht gelöscht werden.
const LIB_CACHE = 'familienkalender-lib-v1';
const LIB_HOST = 'cdn.jsdelivr.net';
const SUPABASE_LIB = 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.120.0/+esm';

self.addEventListener('install', event => {
  event.waitUntil(
    caches.open(CACHE)
      .then(cache => cache.addAll([
        './',
        './manifest.webmanifest',
        './icon-192.png',
        './js/kalender-regeln.js',
        './js/schulferien-bw.js'
      ]))
      // Bibliothek vorab laden; scheitert das, startet die App trotzdem normal
      .then(() => caches.open(LIB_CACHE))
      .then(cache => cache.match(SUPABASE_LIB).then(hit => hit || cache.add(SUPABASE_LIB)))
      .catch(() => {})
      .then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', event => {
  event.waitUntil(
    caches.keys()
      .then(keys => Promise.all(
        keys
          .filter(key =>
            key.startsWith('familienkalender-shell-') &&
            key !== CACHE
          )
          .map(key => caches.delete(key))
      ))
      .then(() => self.clients.claim())
  );
});

// Push-Nachrichten anzeigen
self.addEventListener('push', event => {
  let data = {};

  try {
    data = event.data ? event.data.json() : {};
  } catch {
    data = {
      title: 'Familienkalender',
      body: event.data
        ? event.data.text()
        : 'Du hast eine Erinnerung.'
    };
  }

  const title = data.title || 'Familienkalender';

  // Ziel beim Antippen: nur Adressen innerhalb der App, sonst Startseite
  let targetUrl = new URL('./', self.registration.scope).href;
  if (typeof data.url === 'string') {
    try {
      const candidate = new URL(data.url, self.registration.scope);
      if (candidate.href.startsWith(self.registration.scope)) {
        targetUrl = candidate.href;
      }
    } catch {}
  }

  const options = {
    body: data.body || 'Du hast eine neue Erinnerung.',
    icon: './icon-192.png',
    badge: './icon-192.png',
    data: {
      url: targetUrl
    }
  };

  // Gleicher tag ersetzt eine bereits angezeigte Nachricht (Schutz vor Doppelanzeige)
  if (typeof data.tag === 'string' && data.tag) {
    options.tag = data.tag;
  }

  event.waitUntil(
    self.registration.showNotification(title, options)
  );
});

// Beim Antippen der Nachricht Familienkalender öffnen
self.addEventListener('notificationclick', event => {
  event.notification.close();

  const appUrl =
    event.notification.data?.url ||
    new URL('./', self.registration.scope).href;

  event.waitUntil(
    clients.matchAll({
      type: 'window',
      includeUncontrolled: true
    }).then(async windowClients => {
      for (const client of windowClients) {
        if (client.url.startsWith(self.registration.scope)) {
          await client.navigate(appUrl);
          return client.focus();
        }
      }

      return clients.openWindow(appUrl);
    })
  );
});

// Offline-Unterstützung
self.addEventListener('fetch', event => {
  const url = new URL(event.request.url);

  // Bibliotheken: zuerst aus dem Speicher, sonst laden und merken
  if (event.request.method === 'GET' && url.hostname === LIB_HOST) {
    event.respondWith(
      caches.open(LIB_CACHE).then(cache =>
        cache.match(event.request).then(hit => hit || fetch(event.request).then(response => {
          if (response.ok) cache.put(event.request, response.clone());
          return response;
        }))
      )
    );
    return;
  }

  // Icons, Manifest und eigene Skripte (Feiertage, Ferien, KW) auch offline verfügbar halten
  if (event.request.method === 'GET' && url.origin === self.location.origin &&
      /\.(png|webmanifest|js)$/.test(url.pathname) && !url.pathname.endsWith('/sw.js')) {
    event.respondWith(
      fetch(event.request)
        .then(response => {
          if (response.ok) {
            const copy = response.clone();
            caches.open(CACHE).then(cache => cache.put(event.request, copy));
          }
          return response;
        })
        .catch(() => caches.match(event.request))
    );
    return;
  }

  if (
    event.request.method === 'GET' &&
    new URL(event.request.url).origin === self.location.origin &&
    event.request.mode === 'navigate'
  ) {
    event.respondWith(
      fetch(event.request)
        .then(response => {
          const copy = response.clone();
          caches.open(CACHE).then(cache =>
            cache.put('./', copy)
          );
          return response;
        })
        .catch(() => caches.match('./'))
    );
  }
});
