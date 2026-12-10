# vibe-motion-workbench

macOS 桌面应用的代码和构建脚本位于 [native](native/README.md)。在本机打开 VM Workbench 即可选择素材库、按文件夹浏览 AI 拆解结果、预览媒体和查看样片进度。默认素材库位于 `~/Movies/Coding Cut Library`。

## 早期浏览器预览

本地只读素材库和视频制作进度页。运行 `npm start`，打开终端显示的地址。需要 Node.js 18 或以上。用 `PORT=4200 npm start` 可以切换端口。

## 接入实际项目

放进 `media/library/` 的图片、音频和视频会自动出现在左栏。可以在本机清单里用 `libraryDir` 指向自己的素材目录。隐藏文件和目录不参与扫描。需要附加用途、缩略图、授权或本期引用时，将素材写入清单。

`workspace.json` 是模板演示的清单。可以新建 `workspace.local.json` 覆盖 `project`、`assets`、`shots`，并给 `media` 追加或替换文件映射。浏览器会定期读取清单。也可以把真实路径交给 Codex，请它按工作流 Skill 盘点并填写清单。

- `media` 将素材 ID 映射到相对于项目根目录的文件路径。仅在本机使用的清单也可写绝对路径。播放器只读取清单中明确列出的媒体，服务监听本机回环地址。
- `project.preview` 和 `project.poster` 引用媒体 ID。`duration` 是总时间。`coverage` 是已有的成片时间范围数组，每项为 `[开始秒, 结束秒]`。`previewStart` 可指定单个片段在整片中的起点。
- `assets` 中的 `kind` 支持 `video`、`image`、`audio`、`effect`。素材可通过 `poster` 提供缩略图，以 `start` 和 `end` 指定预览片段。仅在有引用证据时标记 `used: true`。
- `shots` 中的 `start` 和 `end` 是整片秒数。状态可用 `storyboard`、`rendered`、`approved` 或 `unknown`。可选的 `preview` 引用该镜头独立渲染文件。
- `workspace.local.json` 和 `media/library/` 按本地资料处理，已加入 Git 忽略规则。

演示视频、关键帧和音效来源于 [xiaopu-motion-generator 的 Remotion 模板](https://github.com/xiaopu-ai/xiaopu-motion-generator/tree/main/template)。
