const C='amma-v41',CORE=['./','index.html','manifest.webmanifest','icon-192.png','icon-512.png',
 'f/tajawal-arabic-400-normal.woff2','f/tajawal-arabic-500-normal.woff2','f/tajawal-arabic-700-normal.woff2','f/tajawal-arabic-800-normal.woff2',
 'f/tajawal-latin-400-normal.woff2','f/tajawal-latin-500-normal.woff2','f/tajawal-latin-700-normal.woff2','f/tajawal-latin-800-normal.woff2','t/meanings.json'];
self.addEventListener('install',e=>{e.waitUntil(caches.open(C).then(c=>c.addAll(CORE)));self.skipWaiting()});
// remove old caches (including the old per-surah audio bundles)
self.addEventListener('activate',e=>{e.waitUntil(caches.keys().then(ks=>Promise.all(ks.filter(k=>k!==C).map(k=>caches.delete(k)))));self.clients.claim()});
self.addEventListener('fetch',e=>{const u=new URL(e.request.url);if(e.request.method!=='GET'||u.origin!==location.origin)return;
 // audio and fonts never change: cache first
 if((u.pathname.includes('/a/')&&u.pathname.endsWith('.mp3'))||u.pathname.includes('/f/')){
  e.respondWith(caches.open(C).then(async c=>{const hit=await c.match(e.request,{ignoreSearch:true});if(hit)return hit;const r=await fetch(e.request);if(r.ok&&r.status===200)c.put(e.request,r.clone());return r}));return}
 // app files: network first, fall back to cache offline
 e.respondWith(fetch(e.request).then(r=>{if(r.ok){const cp=r.clone();caches.open(C).then(c=>c.put(e.request,cp))}return r}).catch(()=>caches.match(e.request).then(m=>m||caches.match('index.html'))));
});
