// Phone notifications, used by lib/services/push_service_web.dart.
// status(): 'unsupported' | 'install' (iPhone: only installed apps may) |
//           'denied' | 'off' | 'on'
window.instaPush = (function () {
  var API = 'https://tabbqnjagvddphmlvmut.supabase.co/functions/v1/newsroom-admin';
  // Public half of the key pair; the private half is a Supabase secret.
  var KEY = 'BHgjFeQsfLcbPEjMwpp_MHB01bhmQZo8f5EBO-_a7ZcTfI0XCzFxyG0iTAkTatTfFDmubPRkFZO6Ogfc1IFnTWc';

  function supported() {
    return 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window;
  }
  function bytes(text) {
    var raw = atob((text + '==='.slice((text.length + 3) % 4)).replace(/-/g, '+').replace(/_/g, '/'));
    return Uint8Array.from(raw, function (c) { return c.charCodeAt(0); });
  }
  function call(body) {
    return fetch(API, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify(body)
    }).then(function (r) { if (!r.ok) throw new Error('push server ' + r.status); });
  }
  function current() {
    return navigator.serviceWorker.getRegistration('/push/').then(function (r) {
      return r ? r.pushManager.getSubscription() : null;
    });
  }

  async function status() {
    if (!supported()) {
      return /iPhone|iPad/.test(navigator.userAgent) && !navigator.standalone ? 'install' : 'unsupported';
    }
    if (Notification.permission === 'denied') return 'denied';
    if (Notification.permission !== 'granted') return 'off';
    return (await current()) ? 'on' : 'off';
  }

  // Call from a tap: browsers only ask for permission then.
  async function enable() {
    if (!supported()) return status();
    if ((await Notification.requestPermission()) !== 'granted') return status();
    var registration = await navigator.serviceWorker.register('/push-sw.js', { scope: '/push/' });
    for (var i = 0; !registration.active && i < 50; i++) {
      await new Promise(function (done) { setTimeout(done, 100); });
    }
    var subscription = (await registration.pushManager.getSubscription()) ||
        (await registration.pushManager.subscribe({
          userVisibleOnly: true,
          applicationServerKey: bytes(KEY)
        }));
    await call({ action: 'subscribe', subscription: subscription.toJSON() });
    return 'on';
  }

  async function disable() {
    var subscription = await current();
    if (subscription) {
      await subscription.unsubscribe();
      await call({ action: 'unsubscribe', endpoint: subscription.endpoint }).catch(function () {});
    }
    return status();
  }

  return { status: status, enable: enable, disable: disable };
})();
