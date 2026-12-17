// Keeps the last copy of the app, so Bucket opens without a connection.
// Plans are not here: they live in the browser's own database.
const COPIES = 'bucket-app-1';
const FONTS = 'fonts.gstatic.com';

// Only needed once someone opens a PDF, which may be offline.
const LATER = [
  'assets/packages/pdfrx/assets/pdfium.wasm',
  'assets/packages/pdfrx/assets/pdfium_worker.js',
];

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(
  (async () => {
    for (const name of await caches.keys()) {
      if (name.startsWith('bucket-app-') && name !== COPIES) {
        await caches.delete(name);
      }
    }
    await self.clients.claim();
  })(),
));

const ours = (url) =>
  url.origin === self.location.origin || url.hostname === FONTS;

// The page tells what it loaded before this helper was awake.
self.addEventListener('message', (event) => event.waitUntil(
  (async () => {
    const copies = await caches.open(COPIES);
    const later = LATER.map((path) => new URL(path, self.registration.scope).href);
    for (const address of new Set([...event.data, ...later])) {
      if (!ours(new URL(address)) || await copies.match(address)) continue;
      try {
        await copies.add(address);
      } catch (_) {
        // One missing file must not stop the others.
      }
    }
  })(),
));

self.addEventListener('fetch', (event) => {
  const { request } = event;
  if (request.method !== 'GET' || !ours(new URL(request.url))) return;
  event.respondWith(answer(event));
});

// The newest version when there is a connection, the kept one when not.
async function answer(event) {
  const { request } = event;
  const copies = await caches.open(COPIES);
  // These never change, so they are fetched only once.
  if (new URL(request.url).hostname === FONTS) {
    const kept = await copies.match(request);
    if (kept) return kept;
  }
  try {
    const fresh = await fetch(request);
    if (fresh.status === 200) {
      event.waitUntil(copies.put(request, fresh.clone()).catch(() => {}));
    }
    return fresh;
  } catch (problem) {
    const kept = await copies.match(request, { ignoreSearch: true, ignoreVary: true })
      ?? (request.mode === 'navigate' ? await copies.match(self.registration.scope) : null);
    if (kept) return kept;
    throw problem;
  }
}
