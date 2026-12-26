#!/usr/bin/env bash
# Rainy EdgeOne Git 构建：push 到 main 后 EdgeOne 自动跑本脚本部署。
# 输出 dist/（静态前端）+ functions/（/api、/photo 边缘代理到 Cloudflare Worker）。
set -euo pipefail
cd "$(dirname "$0")"


# 仓库结构（EdgeOne Git 构建）：frontend/index.html 为最新前端（文本），
# 二进制素材（图片/视频，内容哈希命名）构建时从线上入口拉取原字节，
# 避免把 5MB 二进制塞进 Git。素材哈希不变，拉到的就是同一份。
SRC=./frontend
[ -f "$SRC/index.html" ] || { echo "找不到 frontend/index.html" >&2; exit 1; }
ASSET_BASE="${ASSET_BASE:-https://diet-diary.shaojiang3199.workers.dev}"

rm -rf dist
mkdir -p dist/assets/pwa
cp "$SRC/index.html" dist/index.html

# 下载页面引用的全部素材 + SW 预缓存素材 + PWA 图标（高清原字节）
{ grep -oE '/assets/[A-Za-z0-9._/-]+' dist/index.html || true
  printf '%s\n' /assets/05f5dc15efc8.webp /assets/080cd9132352.webp \
    /assets/6d9ded24b63f.webp /assets/4b77c6864725.mp4 /assets/a85038a50796.webm \
    /assets/e621e0a466e8.webp /assets/7faaae1df292.webp \
    /assets/pwa/rainy-v6-favicon-64.png /assets/pwa/rainy-v6-icon-192.png /assets/pwa/rainy-v6-icon-512.png \
    /assets/pwa/rainy-v6-icon-maskable-512.png /assets/pwa/rainy-v6-apple-touch-icon.png \
    /assets/pwa/scene-blur.webp
} | sort -u | while read -r a; do
  mkdir -p "dist$(dirname "$a")"
  curl -fsSL --retry 3 -H "x-rainy-edgeone-proxy: 1" "$ASSET_BASE$a" -o "dist$a" || curl -fsSL --retry 3 "https://rainy.deepeed.dpdns.org$a" -o "dist$a"
done

# EdgeOne 同源版：API/照片走本站 /api、/photo 边缘函数代理，不再直连 deepeed/GitHub。
python3 - <<'PY'
from pathlib import Path
p = Path('dist/index.html')
s = p.read_text()
s = s.replace('<link rel="preconnect" href="https://rainy.deepeed.dpdns.org" crossorigin>\n', '')
s = s.replace('<link rel="dns-prefetch" href="https://rainy.deepeed.dpdns.org">\n', '')
s = s.replace('<link rel="preconnect" href="https://sj3199.github.io" crossorigin>\n', '')
s = s.replace("var urls=['/assets/05f5dc15efc8.webp','https://sj3199.github.io/rainy/assets/05f5dc15efc8.webp'];",
              "var urls=['/assets/05f5dc15efc8.webp'];")
s = s.replace("fetch((location.hostname.endsWith('.github.io')?'https://rainy.deepeed.dpdns.org':'')+'/api/identities'",
              "fetch('/api/identities'")
s = s.replace("const API_BASE=location.hostname.endsWith('.github.io')?'https://rainy.deepeed.dpdns.org':'';",
              "const API_BASE='';")
s = s.replace("gi.src='https://sj3199.github.io/rainy'+ASSETS.rainyGateHd",
              "gi.src=ASSETS.rainyGateHd")
s = s.replace("navigator.serviceWorker.register((API_BASE?'sw.js':'/sw.js')+'?v=cache5')",
              "navigator.serviceWorker.register('/sw.js?v=edgeone21')")
p.write_text(s)
PY

cat > dist/rainy-v16.webmanifest <<'EOF'
{"name":"Rainy","short_name":"Rainy","start_url":".","scope":".","display":"standalone","background_color":"#7fdcff","theme_color":"#3ec6f3","icons":[{"src":"/assets/pwa/rainy-v6-icon-192.png","sizes":"192x192","type":"image/png","purpose":"any"},{"src":"/assets/pwa/rainy-v6-icon-512.png","sizes":"512x512","type":"image/png","purpose":"any"},{"src":"/assets/pwa/rainy-v6-icon-maskable-512.png","sizes":"512x512","type":"image/png","purpose":"maskable"}]}
EOF

# 同源真缓存 SW：素材 cache-first、导航秒开后台更新、视频 Range 切片；API/照片不进 SW。
cat > dist/sw.js <<'EOF'
const CACHE='rainy-edgeone-v56';
self.addEventListener('install',e=>{self.skipWaiting();e.waitUntil((async()=>{
  const c=await caches.open(CACHE);
  await Promise.allSettled(['/index.html','/assets/05f5dc15efc8.webp','/assets/080cd9132352.webp',
    '/assets/6d9ded24b63f.webp','/assets/4b77c6864725.mp4','/assets/a85038a50796.webm',
    '/assets/e621e0a466e8.webp','/assets/7faaae1df292.webp','/assets/565da65c2be0.webp'].map(u=>c.add(u)));
})())});
self.addEventListener('activate',e=>{e.waitUntil(caches.keys()
  .then(ks=>Promise.all(ks.filter(k=>k!==CACHE).map(k=>caches.delete(k))))
  .then(()=>self.clients.claim()))});
async function rangeResponse(req,cached){
  const buf=await cached.arrayBuffer();const total=buf.byteLength;
  const m=/bytes=(\d*)-(\d*)/.exec(req.headers.get('range')||'');
  const ct=cached.headers.get('content-type')||'application/octet-stream';
  if(!m)return new Response(buf,{headers:{'content-type':ct,'accept-ranges':'bytes','content-length':String(total)}});
  let start=m[1]?+m[1]:0;let end=m[2]?Math.min(+m[2],total-1):total-1;
  if(!m[1]&&m[2]){start=Math.max(0,total-+m[2]);end=total-1}
  return new Response(buf.slice(start,end+1),{status:206,headers:{'content-type':ct,
    'accept-ranges':'bytes','content-range':'bytes '+start+'-'+end+'/'+total,
    'content-length':String(end-start+1)}});
}
async function cacheFirst(req){
  const cache=await caches.open(CACHE);
  const hit=await cache.match(req.url,{ignoreSearch:true});
  if(hit)return req.headers.get('range')?rangeResponse(req,hit):hit;
  if(req.headers.get('range'))return fetch(req);
  const res=await fetch(req);
  if(res.ok){try{await cache.put(req.url,res.clone())}catch(e){}}
  return res;
}
self.addEventListener('fetch',e=>{
  const req=e.request;if(req.method!=='GET')return;
  const u=new URL(req.url);
  if(u.origin!==location.origin)return;
  if(u.pathname.startsWith('/api/')||u.pathname.startsWith('/photo/'))return;
  if(u.pathname.startsWith('/assets/')){e.respondWith(cacheFirst(req).catch(()=>fetch(req)));return}
  if(req.mode==='navigate'){e.respondWith((async()=>{
    const cache=await caches.open(CACHE);
    const hit=await cache.match('/index.html');
    const net=fetch(req).then(r=>{if(r.ok)cache.put('/index.html',r.clone()).catch(()=>{});return r});
    return hit||net;
  })().catch(()=>fetch(req)))}
});
self.addEventListener('message',e=>{
  if(e.data&&e.data.type==='warm'){e.waitUntil((async()=>{
    const cache=await caches.open(CACHE);const q=[...e.data.urls];
    await Promise.all(Array.from({length:4},async()=>{while(q.length){
      const url=q.shift();try{
        const abs=new URL(url,location.origin).href;
        if(await cache.match(abs,{ignoreSearch:true}))continue;
        const r=await fetch(abs);if(r.ok)await cache.put(abs,r);
      }catch(err){}}}));
  })())}
});
EOF

echo "EdgeOne dist ready: $(find dist -type f | wc -l) files, $(du -sh dist | cut -f1)"

# GitHub Pages 备份入口兼容：同一 build.sh 在 Actions 里产出子路径版
if [ "${GITHUB_ACTIONS:-}" = "true" ]; then
  python3 - <<'PY'
from pathlib import Path
p = Path('dist/index.html'); s = p.read_text()
s = s.replace("const API_BASE='';",
              "const API_BASE=location.hostname.endsWith('.github.io')?'https://rainy.deepeed.dpdns.org':'';")
s = s.replace("fetch('/api/identities'",
              "fetch((location.hostname.endsWith('.github.io')?'https://rainy.deepeed.dpdns.org':'')+'/api/identities'")
s = s.replace("navigator.serviceWorker.register('/sw.js?v=edgeone21')",
              "navigator.serviceWorker.register('sw.js?v=edgeone21')")
s = s.replace('/assets/', 'assets/')
p.write_text(s)
m = Path('dist/rainy-v16.webmanifest'); m.write_text(m.read_text().replace('/assets/', 'assets/'))
w = Path('dist/sw.js'); t = w.read_text()
t = t.replace("'/index.html'", "'index.html'").replace("'/assets/", "'assets/")
t = t.replace("u.pathname.startsWith('/assets/')", "u.pathname.includes('/assets/')")
t = t.replace("cache.match('/index.html')", "cache.match('index.html')")
t = t.replace("cache.put('/index.html'", "cache.put('index.html'")
w.write_text(t)
PY
  echo "GitHub Pages 子路径版已生成"
fi
