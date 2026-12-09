/* IronLog — service worker
   Serve a due cose: rende l'app installabile come PWA e permette di
   notificare il fine recupero via registration.showNotification(), che e'
   l'unico modo che funziona nella PWA installata su Android.
   Cache "prima la rete": i file dell'app arrivano sempre freschi dal home
   server; solo se il server non risponde (Tailscale spento, niente segnale)
   si usa l'ultima copia salvata, cosi' l'app si apre comunque e lavora in
   locale. Le chiamate /api/ non passano mai dalla cache. */

var CACHE = 'ironlog-shell-v2';
var NET_TIMEOUT_MS = 4000;

self.addEventListener('install', function () {
  self.skipWaiting();
});

self.addEventListener('activate', function (event) {
  event.waitUntil(
    caches.keys().then(function (keys) {
      return Promise.all(keys.filter(function (k) { return k !== CACHE; })
        .map(function (k) { return caches.delete(k); }));
    }).then(function () { return self.clients.claim(); })
  );
});

self.addEventListener('fetch', function (event) {
  var req = event.request;
  if (req.method !== 'GET') return;
  var url = new URL(req.url);
  if (url.origin !== self.location.origin) return;
  if (url.pathname.indexOf('/api/') === 0) return;
  // solo i file dell'app (stessa cartella del service worker)
  var scope = new URL(self.registration.scope).pathname;
  if (url.pathname.indexOf(scope) !== 0) return;

  event.respondWith(new Promise(function (resolve) {
    var done = false;
    function fromCache() {
      return caches.match(req, { ignoreSearch: true }).then(function (hit) {
        if (hit || req.mode !== 'navigate') return hit;
        return caches.match(scope).then(function (h) { return h || caches.match(scope + 'index.html'); });
      });
    }
    var timer = setTimeout(function () {
      fromCache().then(function (hit) { if (hit && !done) { done = true; resolve(hit); } });
    }, NET_TIMEOUT_MS);
    // no-cache: il browser ricontrolla sempre con il server invece di usare
    // la sua copia HTTP, che poteva restituire una versione vecchia dell'app.
    fetch(req.url, { cache: 'no-cache', credentials: 'same-origin' }).then(function (res) {
      clearTimeout(timer);
      if (res && res.ok) {
        var copy = res.clone();
        caches.open(CACHE).then(function (c) { return c.put(req, copy); });
      }
      if (!done) { done = true; resolve(res); }
    }).catch(function () {
      clearTimeout(timer);
      fromCache().then(function (hit) {
        if (done) return;
        done = true;
        resolve(hit || Response.error());
      });
    });
  }));
});

// Toccare la notifica porta la finestra in primo piano
self.addEventListener('notificationclick', function (event) {
  event.notification.close();
  event.waitUntil(
    self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (list) {
      for (var i = 0; i < list.length; i++) {
        if ('focus' in list[i]) return list[i].focus();
      }
      if (self.clients.openWindow) return self.clients.openWindow('./');
    })
  );
});

/* Push dal home server (fine recupero programmato con l'app chiusa o il
   telefono bloccato). */
self.addEventListener('push', function (event) {
  var data = {};
  try {
    data = event.data ? event.data.json() : {};
  } catch (e) {
    data = { body: event.data ? event.data.text() : '' };
  }
  event.waitUntil(
    self.registration.showNotification(data.title || 'IronLog', {
      body: data.body || '',
      tag: data.tag || 'ironlog-push',
      icon: 'icon-192.png',
      badge: 'icon-192.png'
    })
  );
});

self.addEventListener('message', function (event) {
  if (event.data === 'skip-waiting') self.skipWaiting();
});
