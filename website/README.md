# Felt 官网

在本目录用 `npm ci` 安装依赖，运行 `npm run dev` 本地开发。运行 `npm run build` 生成静态站点到 `out/`，可用 `python3 -m http.server 3000 -d out` 预览。

Vercel 使用 `website` 作为根目录，从 `main` 构建生产站点。发布新版客户端后，更新 `app/page.tsx` 中的 DMG 地址、版本和兼容性说明，并按需从仓库的 `Docs/Images` 同步截图到 `public/`。

演示只播放预设文字。若系统快捷键被桌面客户端占用，可直接点击播放。
