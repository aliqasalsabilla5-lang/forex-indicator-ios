/* Aplikasi iOS: WKWebView tidak punya Service Worker / Web Push. Pengganti kecil ini membuat kode push web yang ada
   (fi-hub.js, fi-auth.js, fi-alerts.js, fi-bot.js) tetap jalan; langganan sebenarnya lewat APNs di sisi native. */
(function () {
  var S = window.__FI_NATIVE__ || {}, H = window.webkit.messageHandlers.fiNative, perm = S.perm || 'default';
  function call(op, a) { var m = a || {}; m.op = op; return H.postMessage(m); }
  function N(t, o) {
    o = o || {};
    call('notify', { title: String(t || ''), body: String(o.body || ''), tag: String(o.tag || ''), url: String((o.data && o.data.url) || '') });
  }
  N.requestPermission = function (cb) { return call('perm').then(function (p) { perm = p; if (cb) cb(p); return p; }); };
  Object.defineProperty(N, 'permission', { get: function () { return perm; } });
  function sub(ep) {
    return { endpoint: ep, expirationTime: null, options: { userVisibleOnly: true, applicationServerKey: null },
      getKey: function () { return null; },
      toJSON: function () { return { endpoint: ep, expirationTime: null, keys: { p256dh: '', auth: '' } }; },
      unsubscribe: function () { return call('unsubscribe').then(function () { S.ep = ''; return true; }); } };
  }
  var pm = {
    getSubscription: function () { return Promise.resolve(S.ep ? sub(S.ep) : null); },
    subscribe: function () {
      return call('subscribe').then(function (ep) {
        if (!ep) throw new Error('Notifikasi belum diizinkan. Buka Pengaturan iPhone › forex-indicator › Notifikasi.');
        perm = 'granted'; S.ep = ep; return sub(ep);
      });
    },
    permissionState: function () { return Promise.resolve(perm === 'default' ? 'prompt' : perm); }
  };
  var noop = function () {};
  var reg = { scope: location.origin + '/', installing: null, waiting: null, active: { state: 'activated', postMessage: noop },
    pushManager: pm, addEventListener: noop, removeEventListener: noop,
    showNotification: function (t, o) { N(t, o); return Promise.resolve(); },
    getNotifications: function () { return Promise.resolve([]); },
    update: function () { return Promise.resolve(reg); }, unregister: function () { return Promise.resolve(true); } };
  var sw = { controller: null, ready: Promise.resolve(reg), addEventListener: noop, removeEventListener: noop,
    register: function () { return Promise.resolve(reg); }, getRegistration: function () { return Promise.resolve(reg); },
    getRegistrations: function () { return Promise.resolve([reg]); } };
  try { Object.defineProperty(navigator, 'serviceWorker', { value: sw, configurable: true }); } catch (e) {}
  try { Object.defineProperty(navigator, 'standalone', { value: true, configurable: true }); } catch (e) {}
  window.Notification = N;
  window.PushManager = function () {};
})();
