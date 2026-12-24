# Rainy（腾讯 EdgeOne 正式入口）

正式入口：https://rainy.deepeed.dpdns.org （腾讯 EdgeOne Makers 免费版，
全球可用区不含中国大陆、免备案；免费 HTTPS 证书已绑定）

## 仓库结构（EdgeOne Git 自动部署）

push 到 `main` 后 EdgeOne 自动构建部署，无需再手动上传 zip。

- `frontend/index.html`：最新前端（文本；改页面就改这里再 push）
- `build.sh`：构建脚本。组装 `dist/`，把前端改成同源 API，
  生成 EdgeOne 版 `sw.js`/manifest；二进制素材（图片/视频，内容哈希命名）
  构建时从线上入口拉取原字节，不进 Git。GitHub Actions 里跑同一脚本
  会产出 Pages 子路径备份版。
- `functions/`：边缘函数，`/api/*`、`/photo/*` 同源反向代理到
  Cloudflare Worker 回源 `diet-diary.shaojiang3199.workers.dev`
  （带 `x-rainy-edgeone-proxy: 1` 标记；无标记直连 workers.dev 一律 404。
  代理目标绝不能写 rainy 域名本身，否则循环）。
- `edgeone.json`：构建命令 `bash build.sh`、输出 `dist`、素材长缓存头。

后端不变：Cloudflare Worker `diet-diary` + D1 数据库 + KV 照片 +
Muse Gadget 中转。GitHub Pages 入口 https://sj3199.github.io/rainy/ 为备份。

新 Muse 接手先读 [HANDOVER.md](HANDOVER.md)（配对/中转/旁聊命名/防火墙/部署全在里面）。
