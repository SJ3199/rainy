#!/usr/bin/env bash
set -euo pipefail
BASE=https://rainy.deepeed.dpdns.org
rm -rf dist && mkdir -p dist/assets/pwa
curl -fsSL "$BASE/" -o dist/index.html
# 下载页面引用的全部静态素材（图片/视频/图标），保持高清原字节
grep -oE '/assets/[A-Za-z0-9._/-]+' dist/index.html | sort -u | while read -r a; do
  mkdir -p "dist$(dirname "$a")"
  curl -fsSL "$BASE$a" -o "dist$a"
done
for i in favicon-64.png icon-192.png icon-512.png icon-maskable-512.png apple-touch-icon.png; do
  curl -fsSL "$BASE/assets/pwa/$i" -o "dist/assets/pwa/$i" || true
done
# 素材改相对路径，适配 GitHub Pages 子路径 /rainy/
sed -i 's|/assets/|assets/|g' dist/index.html
cat > dist/manifest.webmanifest <<'EOF'
{"name":"Rainy","short_name":"Rainy","start_url":".","scope":".","display":"standalone","background_color":"#7fdcff","theme_color":"#3ec6f3","icons":[{"src":"assets/pwa/icon-192.png","sizes":"192x192","type":"image/png","purpose":"any"},{"src":"assets/pwa/icon-512.png","sizes":"512x512","type":"image/png","purpose":"any"},{"src":"assets/pwa/icon-maskable-512.png","sizes":"512x512","type":"image/png","purpose":"maskable"}]}
EOF
# 真缓存 SW：素材 cache-first（哈希名不变）、导航缓存秒开后台更新、
# 视频 Range 从缓存应答、warm 并行预加载。旧空壳 SW 每次打开重下全部视频。
cat > dist/sw.js <<'EOF'
const CACHE='rainy-gh-v6';
const SCOPE=new URL('./',self.location.href).href;
self.addEventListener('install',e=>{self.skipWaiting();e.waitUntil((async()=>{
  const c=await caches.open(CACHE);
  await Promise.allSettled(['index.html','assets/05f5dc15efc8.webp','assets/080cd9132352.webp',
    'assets/6d9ded24b63f.webp','assets/444c26441216.mp4','assets/a85038a50796.webm',
    'assets/e621e0a466e8.webp','assets/7faaae1df292.webp']
    .map(u=>c.add(new URL(u,SCOPE).href)));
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
  if(req.headers.get('range'))return fetch(req); /* 未缓存视频渐进播放，不等整文件 */
  const res=await fetch(req);
  if(res.ok){try{await cache.put(req.url,res.clone())}catch(e){}}
  return res;
}
self.addEventListener('fetch',e=>{
  const req=e.request;if(req.method!=='GET')return;
  const u=new URL(req.url);
  if(u.origin===location.origin&&u.pathname.includes('/assets/')){
    e.respondWith(cacheFirst(req).catch(()=>fetch(req)));return}
  if(req.mode==='navigate'){e.respondWith((async()=>{
    const cache=await caches.open(CACHE);
    const hit=await cache.match(new URL('index.html',SCOPE).href);
    const net=fetch(req).then(r=>{if(r.ok)cache.put(new URL('index.html',SCOPE).href,r.clone()).catch(()=>{});return r});
    return hit||net; /* 有缓存秒开，网络后台更新 */
  })().catch(()=>fetch(req)))}
});
self.addEventListener('message',e=>{
  if(e.data&&e.data.type==='warm'){e.waitUntil((async()=>{
    const cache=await caches.open(CACHE);const q=[...e.data.urls];
    await Promise.all(Array.from({length:4},async()=>{while(q.length){
      const url=q.shift();try{
        const abs=new URL(url,SCOPE).href;
        if(await cache.match(abs,{ignoreSearch:true}))continue;
        const r=await fetch(abs);if(r.ok)await cache.put(abs,r);
      }catch(err){}}}));
  })())}
});
EOF
ls -la dist dist/assets | head -40

# 前端视觉与 deepeed 保持一致：工作流每次从 Worker 拉最新版
# 登录占位图为动画干净透明帧

# 登录页静态高清小人同步

# 静态图透明版同步

# 注册页紧凑 + 输完密码实时进主页同步

# API 合并登录秒进同步

# 注册页小人图修复同步
