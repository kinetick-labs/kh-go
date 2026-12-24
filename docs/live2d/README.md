# 酒馆 · Live2D 模型包

> 面向给酒馆角色导入 Live2D 模型的作者。酒馆角色有 Live2D 包时，视觉小说舞台用该包绘制。

## 支持范围

| 项 | 结论 | 依据 |
|---|---|---|
| 运行库 | 官方 Cubism Web 运行库，摘要钉在 App 内；作者不能替换 | `app/lib/tavern/live2d_pack.dart` 的 `live2dRuntimeDigest` |
| 模型格式 | 只认 **.moc3**；Cubism 3 及以后编辑器导出的模型都走这条路 | `live2d_pack.dart` |
| Cubism 2 | **不支持**。`.moc` + `model.json` 会被拒 | `Live2dPackProblem.legacyModel` |
| 包结构 | zip 可以是带 `runtime/` 与 `character/` 的完整包，或只有模型文件的文件夹 | `live2d_pack.dart` |

**不要试图改运行库。** 包里如果带 `runtime/`，它的 SHA-256 摘要必须和 App 里钉死的那份一致，否则整包拒收。

## 最小可用包

把模型的一个文件夹打成 zip。zip 根目录直接是模型内容，或者整个文件夹作为唯一的顶层目录（安装器会把它剥掉）：

```
my-model.zip
├─ my.model3.json
├─ my.moc3
├─ textures/ …
└─ 可选：*.exp3.json、*.motion3.json、*.physics3.json、*.pose3.json、*.wav、*.mp3
```

规则（都在 `live2d_pack.dart` 的安装流程里）：

- **必须有** `.model3.json`。
- `character/` 只收这些扩展名：`.json .moc3 .png .jpg .jpeg .webp .wav .mp3 .txt .md`。
- 路径必须是相对路径，不能跳出包目录。
- 解压后体积与文件数有上限（400 MiB、4000 个文件）。

完整包需要 `runtime/live2dcubismcore.min.js` 与 `character/index.json`。裸模型 zip 会被装进 `character/`，并补上 `character.json` 与 `index.json`。

## 导入

在酒馆角色页选择 Live2D 包。包按角色存放在应用支持目录的 `tavern/live2d/` 下。角色卡也可以用 `extensions.dshgo.live2d` 指向已导入的包（见 [docs/design/roleplay.md](../design/roleplay.md)）。
