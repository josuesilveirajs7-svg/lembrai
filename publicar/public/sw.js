// Deixa o Lembraí abrir sem internet. Os dados ficam com o Firestore.
const CACHE = 'lembrai-3';
const FIXOS = ['https://fonts.gstatic.com', 'https://www.gstatic.com'];

const serve = (url) => {
  const u = new URL(url);
  if (u.origin === location.origin) return !u.pathname.startsWith('/api/') && !u.pathname.endsWith('/sw.js');
  return FIXOS.includes(u.origin);
};

addEventListener('install', () => skipWaiting());
addEventListener('activate', (e) => e.waitUntil((async () => {
  for (const c of await caches.keys()) if (c !== CACHE) await caches.delete(c);
  await clients.claim();
})()));

addEventListener('message', (e) => e.waitUntil((async () => {
  const c = await caches.open(CACHE);
  await Promise.all(e.data.filter((u) => u.startsWith('http') && serve(u)).map(async (u) => {
    if (await c.match(u)) return;
    try { const r = await fetch(u); if (r.ok) await c.put(u, r); } catch (_) {}
  }));
})()));

async function responde(req, e) {
  const c = await caches.open(CACHE);
  const url = new URL(req.url);
  const chave = req.mode === 'navigate' ? url.origin + new URL(registration.scope).pathname : req.url;
  const guardado = await c.match(chave);
  // Arquivos com versão no endereço, ou grandes e estáveis, não mudam.
  const estavel = url.origin !== location.origin || (url.pathname.includes('/ocr/') || url.pathname.endsWith('/opencv.js'));
  if (guardado && estavel) return guardado;
  const rede = fetch(req).then(async (r) => {
    if (r.ok) await c.put(chave, r.clone());
    return r;
  });
  if (!guardado) return rede;
  e.waitUntil(rede.catch(() => {}));
  // Internet lenta: usa o que está guardado.
  return Promise.race([
    rede.catch(() => guardado),
    new Promise((ok) => setTimeout(() => ok(guardado), 4000)),
  ]);
}

addEventListener('fetch', (e) => {
  if (e.request.method === 'GET' && serve(e.request.url)) e.respondWith(responde(e.request, e));
});

addEventListener('push', (e) => {
  const a = e.data?.json() ?? {};
  e.waitUntil(registration.showNotification(a.titulo || 'Lembraí', {
    body: a.corpo, icon: 'icons/lembrai-192.png', badge: 'icons/selo.png',
    tag: a.id, renotify: !!a.id, data: a.id, lang: 'pt-BR',
  }));
});

addEventListener('notificationclick', (e) => {
  e.notification.close();
  const id = e.notification.data;
  e.waitUntil((async () => {
    const [aberta] = await clients.matchAll({ type: 'window', includeUncontrolled: true });
    if (!aberta) return clients.openWindow(id === 'teste' ? './' : './?evento=' + encodeURIComponent(id));
    await aberta.focus();
    if (id !== 'teste') aberta.postMessage({ evento: id });
  })());
});
