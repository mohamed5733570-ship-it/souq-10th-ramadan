importScripts("https://cdn.onesignal.com/sdks/web/v16/OneSignalSDK.sw.js");
const V="so-v2",SHELL=["index.html","manifest.json","icon-192.png"];
self.addEventListener("install",e=>{e.waitUntil(caches.open(V).then(c=>c.addAll(SHELL)).catch(()=>{}));self.skipWaiting()});
self.addEventListener("activate",e=>{e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(x=>x!=V).map(x=>caches.delete(x)))).then(()=>self.clients.claim()))});
self.addEventListener("fetch",e=>{const r=e.request,u=new URL(r.url);if(r.method!="GET"||u.origin!=location.origin)return;
if(r.mode=="navigate"&&(/index\.html$/.test(u.pathname)||/\/$/.test(u.pathname))){e.respondWith(fetch(r).then(res=>{const cp=res.clone();caches.open(V).then(c=>c.put("index.html",cp));return res}).catch(()=>caches.match("index.html")));return}
if(/\.(png|json)$/.test(u.pathname))e.respondWith(caches.match(r).then(h=>h||fetch(r)))});
