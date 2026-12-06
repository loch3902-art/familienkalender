
const CACHE = 'familienkalender-shell-v4';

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

  const options = {
    body: data.body || 'Du hast eine neue Erinnerung.',
    icon: './icon-192.png',
    badge: './icon-192.png',
    data: {
      url: new URL('./', self.registration.scope).href
    }
  };

  event.waitUntil(
    self.registration.showNotification(title, options)
  );
});

// Beim Antippen der Nachricht Familienkalender öffnen
self.addEventListener('notificationclick', event => {
  event.notification.close();

  const appUrl = new URL(
    './',
    self.registration.scope
  ).href;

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
