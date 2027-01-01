// Visitor statistics (Google Analytics), used by
// lib/services/analytics_service_web.dart.
//
// Statistics only: advertising use and the collection of anything people
// type are switched off. Readers whose browser asks not to be tracked are
// left out. Loaded after the app, so it never delays the news.
window.instaStats = (function () {
  var ID = 'G-E2FK7FQKM5';
  var live = location.hostname === 'instanews.live' &&
      !navigator.globalPrivacyControl && navigator.doNotTrack !== '1';
  window.dataLayer = window.dataLayer || [];
  function gtag() { window.dataLayer.push(arguments); }

  if (live) {
    gtag('consent', 'default', {
      analytics_storage: 'granted',
      ad_storage: 'denied',
      ad_user_data: 'denied',
      ad_personalization: 'denied'
    });
    gtag('js', new Date());
    gtag('config', ID, {
      allow_google_signals: false,
      allow_ad_personalization_signals: false
    });
    var load = function () {
      var script = document.createElement('script');
      script.async = true;
      script.src = 'https://www.googletagmanager.com/gtag/js?id=' + ID;
      document.head.appendChild(script);
    };
    window.addEventListener('flutter-first-frame', function () { setTimeout(load, 1500); }, { once: true });
  }

  return {
    // Each story counts as a page, so the Pages report shows the most read.
    story: function (title, url, category) {
      if (live) gtag('event', 'page_view', { page_title: title, page_location: url, content_group: category });
    },
    event: function (name, method, item) {
      if (live) gtag('event', name, { method: method, item_id: item });
    }
  };
})();
