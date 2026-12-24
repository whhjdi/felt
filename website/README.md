# Felt 官网

在本目录用 `npm ci` 安装依赖，运行 `npm run dev` 本地开发。运行 `npm run build` 生成静态站点到 `out/`，可用 `python3 -m http.server 3000 -d out` 预览。

[线上官网](https://felt-mac.vercel.app/) 部署在 Vercel，使用 `website` 作为根目录，从 `main` 构建生产站点。下载按钮指向 GitHub 最新发布页。发布新版客户端后，核对兼容性说明，并按需更新 `public/` 中首页和试说区的浅色、深色截图。

演示只播放预设文字。若系统快捷键被桌面客户端占用，可直接点击播放。
