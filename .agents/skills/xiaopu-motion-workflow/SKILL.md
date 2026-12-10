---
name: xiaopu-motion-workflow
description: "配合 xiaopu-motion-generator 拆解参考视频和镜头、制作可复用 Remotion 动效、整理个人风格和素材库，或分阶段制作和审核知识动画。适用于按时间段分析镜头、建立只读素材索引、查看当前预览进度和复盘入库。"
---

# 小普动效工作流

按当前请求选择任务。单项任务交付所请求的结果。整期制作沿用原 Skill 的阶段审核。

## 选择任务

| 用户想做什么 | 阅读 |
|---|---|
| 拆一条完整参考片，挑出可借鉴的手法 | [拆视频与制作动效](references/reference-and-effects.md)「拆整片」 |
| 细拆一张图或一小段视频，找实现路线 | [拆视频与制作动效](references/reference-and-effects.md)「细拆一镜」 |
| 把已选手法做成可以跨期使用的组件 | [拆视频与制作动效](references/reference-and-effects.md)「制作效果组件」 |
| 用自己的作品和口播建立个人风格 | [维护个人库](references/personal-library.md)「提炼个人风格」 |
| 看库里实际有什么，能播哪一版，画面做到哪里 | [维护个人库](references/personal-library.md)「盘点素材和视频进度」 |
| 用自己的库启动一期知识动画 | [制作和审核](references/production.md)「启动新一期」 |
| 审分镜、修画面字和动画卡点 | [制作和审核](references/production.md)「审镜头和改版」 |
| 排配乐、动作音效和混音 | [制作和审核](references/production.md)「配乐和音效」 |
| 完片后沉淀规则、素材、动效和读法 | [维护个人库](references/personal-library.md)「完片复盘」 |

## 调用原 Skill

需要拆片脚本、模板、渲染、审核或混音时，从当前可用的 Skill 中定位 `xiaopu-motion-generator`。常见位置是项目的 `.agents/skills/xiaopu-motion-generator/` 或用户的 `~/.agents/skills/xiaopu-motion-generator/`。读取它的 `SKILL.md` 和当前任务相关的参考文件。脚本和组件以实际安装版本为准。缺少原 Skill 时，先完成能直接从现有素材核实的工作，再指出哪些步骤需要 [原工程](https://github.com/xiaopu-ai/xiaopu-motion-generator)。

制作时优先采用用户已确认的本期选择和个人库。涉及外部参考时，记录出处和时间点。把可见或可量的事实、实现推断、待核实内容写清楚。
