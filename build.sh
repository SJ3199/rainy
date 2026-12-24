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
cat > dist/sw.js <<'EOF'
self.addEventListener('install',e=>{self.skipWaiting()});
self.addEventListener('activate',e=>{e.waitUntil(caches.keys().then(ks=>Promise.all(ks.map(k=>caches.delete(k)))).then(()=>self.clients.claim()))});
self.addEventListener('fetch',e=>{if(e.request.method==='GET')e.respondWith(fetch(e.request))});
EOF
ls -la dist dist/assets | head -40

# 前端视觉与 deepeed 保持一致：工作流每次从 Worker 拉最新版
# 登录占位图为动画干净透明帧

# 登录页静态高清小人同步

# 静态图透明版同步
