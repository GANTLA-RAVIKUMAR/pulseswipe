// Shows phone notifications, also while the app is closed. Registered with
// its own scope (/push/) so it never interferes with Flutter's worker.

self.addEventListener('install', function () { self.skipWaiting(); });

self.addEventListener('push', function (event) {
  var data = {};
  try { data = event.data ? event.data.json() : {}; } catch (e) {}
  event.waitUntil(self.registration.showNotification(data.title || 'InstaNews', {
    body: data.body || '',
    icon: '/icons/Icon-192.png',
    image: data.image,
    badge: '/icons/badge.png',
    data: { url: data.url || '/' }
  }));
});

self.addEventListener('notificationclick', function (event) {
  event.notification.close();
  event.waitUntil(self.clients.openWindow(event.notification.data.url));
});
