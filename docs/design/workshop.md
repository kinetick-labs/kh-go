# 创意工坊（App 客户端与公开主机契约）

职责：定义主题包、像素宠物与 Live2D 伙伴在 App 端的浏览/安装/导出/投稿状态机，以及公开工坊主机的 GitHub 身份认证与下载契约。KH Go 不部署该主机。

## 核心入口路径

| 模块 | 路径 |
|---|---|
| App 状态、模型与账户 | `app/lib/state/workshop_*_state.dart`、`app/lib/workshop/` |
| App 工坊页面（发现/已安装/我的投稿/发布） | `app/lib/ui/workshop/`（`workshop_screen.dart`, `workshop_browse.dart`, `workshop_installed.dart`, `workshop_mine.dart`, `workshop_publish_page.dart`） |
| 公开工坊主机 | `https://go.chimneys.ai` |

## 1. 公开主机契约与发布不变量

- **投稿状态**：公开主机保存投稿状态；管理员可通过 `POST /api/workshop/v1/admin/submissions/<id>/withdraw` 终止未完成的废弃 draft/pending/rejected 释放预留，通过 `POST /api/workshop/v1/admin/submissions/patch-meta` 批量原子补改受控 `category`（按 `kind` 白名单）、`tags`（≤8 条、每条 ≤32 码点）、`description`（≤512 码点）与 `title`。KH Go 不部署该主机。
- **单 ZIP、公开预览与互动统计**：每条已发布版本以不可变单 ZIP + 独立预览图提供下载，客户端按固定地址与摘要校验；上传大小上限 50 MiB。互动统计聚合安装量、免登录点赞、口碑短签及创作者鲸屿编号。
- **身份与风控**：浏览、点赞、主题临时预览与安装匿名免登录；投稿、查看「我的投稿」（含作品数据与创作者徽章）与举报要求 GitHub Device Flow 登录（向用户显式披露仅读用户名与 ID，不动仓库）。格式校验通过直接上架，举报交审核员人工处理（不因举报自动下架），支持作者自行撤回与管理员审核下架。
- **App 端视觉画廊与桌搭分享**：「发现」采用双列视觉卡片网格（品类/受控分类/标签筛选 + 4 种排序），主题包支持对话页与全 App 临时预览（不改动当前主题、不留临时文件、关闭自动还原）；「已安装」支持「分享我的桌搭」离线打包分享。

## 2. App 客户端数据层与恢复不变量

- **撤回/封禁单调不可逆**：目录刷新必须保留本地已知的 `withdrawn` 与 `blockedVersions` 记录——新响应不得把已被禁版本重新标记为可安装；离线时「已安装」页照常可用。
- **包校验一致性**：投稿前 App 端与公开主机共享同一套校验边界（宠物见 `app/tool/pet-pack.rules.json` 与 `docs/pets/README.md`；伙伴见 `docs/live2d/README.md` 与 `tooling/companion/fixtures/live2d-core-sources-v1.json`；主题包见 [theme-packs.md](theme-packs.md)）。伙伴换包强制校验完整度与摘要。
- **投稿待结算记录恢复**：
  - 本地未完成记录损坏或清不掉时提供显式「放下这条记录」：若尚未获得服务端 `result`，清空 pending/prepared 回 `idle` 并重置 `rightsConfirmed=false`（不自动重发 POST）；若已有 `result` 仅落盘失败，保留原 `result` 与请求号映射回到 `complete`。
  - 仅删除本机记录，不自动撤回工坊已收到的投稿。

## 最小验证命令

```bash
(cd app && flutter test test/workshop/)
```
