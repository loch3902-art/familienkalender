
const CACHE = 'familienkalender-shell-v5';

self.addEventListener('install', event => {
  event.waitUntil(
    caches.open(CACHE)
      .then(cache => cache.addAll([
        './',
        './manifest.webmanifest'
      ]))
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
