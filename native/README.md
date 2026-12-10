# VM Workbench for macOS

在 macOS 14 或以上使用。原生窗口通过 SwiftUI、AppKit 和 AVKit 读取并播放本地内容。

## 打开和浏览素材库

打开应用后可以选一个已有文件夹作为库，也可以在选择器中新建文件夹。应用记住最近打开的库。左侧网格按实际子目录展示文件夹，打开分类后可预览对应的素材。Codex 可以直接把拆解成果写到库内的分类目录，应用会定期读取变化。

普通视频、图片、音频、字体以及笔记可直接读取。一个效果可以按以下结构放在一个子目录里。单个镜头的拆解、可复用动效和样片都适用。

```text
动效/运镜/纵深分层/
  entry.json
  预览.mp4
  封面.jpg
  说明.md
  layers.tsx
```

`entry.json` 可选，命名为 `effect.json` 或 `asset.json` 也可以。有 `预览.mp4`、`preview.mp4` 或 `demo.mp4` 的子目录可自动聚合。其他文件按普通素材识别。

```json
{
  "name": "纵深分层",
  "kind": "effect",
  "category": "动效 / 运镜",
  "preview": "预览.mp4",
  "thumbnail": "封面.jpg",
  "notes": "说明.md",
  "description": "先展示整体，再拆开各层。",
  "source": "用户自制",
  "sourceTime": "参考片 02:15–02:25"
}
```

文件引用均相对于该条目目录。`kind` 可用 `effect`、`video`、`image`、`audio`、`font`、`note`、`code`。样片可用 `shots` 提供对应到预览的秒数和阶段，每个镜头包含 `name`、`start`、`end` 和 `status`。状态可用 `rendered`、`approved`、`storyboard` 或留为其他待确认值。可以用 `featured: true` 把条目放在列表前面。

## 本机重建

```sh
native/build-app.sh
```

脚本输出签名的 `native/build/VM Workbench.app`。初始库的默认位置为 `~/Movies/Coding Cut Library`，可把其他目录作为脚本的第一个参数。需要从原版素材重建初始库时，运行 `python3 native/seed-library.py --help`。
