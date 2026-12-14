/* Authors only need to edit this file; see site/home/README.md for instructions. All content is public, so do not enter secrets or private information. Put images in assets/author/. The avatar and QR code can only use the assets/ path on this site: the page CSP only allows loading images from this site, and external images will not display. Empty links do not navigate; leaving contributors blank will not generate fictional names. Refresh the page after saving.*/
window.DSH_GO_CONFIG = {
  // Share metadata: after filling it in, run npm run prepare:publish to write into the static HTML.
  // When not changing the brand, keep the title and description; for siteUrl enter the final full URL; directory URLs end with /.
  metadata: {
    title: "DSH Go · 万物皆插件，随身而行",
    description: "DSH Go，由 DSH-TUI 作者 ccchimneyyy 精心打造的非官方 DeepSeek Harness 移动应用。万物皆插件，现在随身而行。",
    siteUrl: "https://go.chimneys.ai/",
    shareImage: "assets/author/share.png", // Optional: local image or full HTTPS image URL, recommended 1200×630 PNG/JPEG
    shareImageAlt: "DSH Go 的手机和平板界面：把 DeepSeek Harness 装进口袋"
  },
  author: {
    avatar: "assets/dsh-go.svg", // Replace with assets/author/avatar.png
    id: "ccch1mneyyy",
    message: "DSH Go 是由 DSH-TUI 作者 ccchimneyyy 精心打造的非官方 DeepSeek Harness 手机客户端。我们希望把「万物皆插件」的体验带到手机上，让灵感不受地点限制。"
  },
  download: {
    label: "下载 DSH Go",
    platform: "Android 8.0+",
    title: "获取 DSH Go",
    description: "DSH Go 1.0 已发布，支持 Android 8.0 及以上的手机。下载页列出了当前可用的下载线路。",
    qrImage: "assets/author/download-qr-chimneys.png", // The content is the url below; when changing url, regenerate and change the filename
    qrNote: "扫码打开下载页",
    url: "https://go.chimneys.ai/download", // Download entry: download page; in WeChat and QQ it prompts to switch browsers
    urlLabel: "打开下载页",
    altUrl: "https://github.com/ccch1mneyyy/dsh-go/releases/latest", // Second entry: latest GitHub Releases version; hidden when empty
    altLabel: "从 GitHub 下载"
  },
  // The code box and Star bubble both link here; the Star count on the bubble comes from /api/github/stars on this site
  // provided by services/share-worker/src/github.ts, which always queries ccch1mneyyy/dsh-go.
  repository: {
    label: "github / ccch1mneyyy / dsh-Go", // The entire line of text can be modified
    url: "https://github.com/ccch1mneyyy/dsh-Go"
  },
  // Three rows scroll from right to left. Each item can specify row: 1, 2, or 3; if omitted, rows are assigned in turn.
  // name is only used for names without platform links. The platform object label is the display name for that platform.
  // Example: { name: Contributor ID, row: 1 }
  // 示例：{ github: { label: "GitHub ID", url: "https://github.com/用户名" }, row: 2 }
  // 示例：{ bilibili: { label: "B站昵称", url: "https://space.bilibili.com/数字ID" } }
  // Write both github and bilibili in the same item to get GitHub ID / Bilibili nickname.
  contributors: [
    { github: { label: "ccch1mneyyy", url: "https://github.com/ccch1mneyyy" }, row: 1 }
  ]
};
