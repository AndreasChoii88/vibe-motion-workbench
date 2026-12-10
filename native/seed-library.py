#!/usr/bin/env python3
"""Initialize a starter folder from the actual upstream assets available locally."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
from tempfile import NamedTemporaryFile


def write_new(target, content):
    try:
        with target.open("x", encoding="utf-8") as output:
            output.write(content)
    except FileExistsError:
        pass


def copy_new(source, target):
    if source.is_file() and not target.exists():
        shutil.copy2(source, target)


def package(folder, **metadata):
    write_new(folder / "entry.json", json.dumps(metadata, ensure_ascii=False, indent=2) + "\n")


def encode(target, options):
    if target.exists():
        return
    with NamedTemporaryFile(dir=target.parent, suffix=target.suffix) as stage:
        subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", *options, stage.name], check=True)
        shutil.copy2(stage.name, target)


def clip(source, target, start, duration):
    encode(target, [
        "-ss", str(start), "-i", str(source), "-t", str(duration), "-an",
        "-c:v", "libx264", "-preset", "fast", "-crf", "20", "-pix_fmt", "yuv420p",
        "-movflags", "+faststart",
    ])


def frame(source, target, time):
    encode(target, ["-ss", str(time), "-i", str(source), "-frames:v", "1", "-vf", "scale=480:-2", "-q:v", "3"])


OFFICIAL = [
    ("入场与退场", "多层大字砸入", "title.jpg", "让大字缩小落定，适合标题或该句的核心词。", ["motion.tsx", "faceType.tsx", "titlefx.tsx"]),
    ("入场与退场", "墨迹扫出", "ink.jpg", "以遮罩揭开文字，可以配合口播逐步显现。", ["motion.tsx", "faceType.tsx"]),
    ("运镜", "纵深分层", "layers.jpg", "先展示整体，再沿纵深展开，让观众看清结构。", ["layers.tsx"]),
    ("转场", "钻进窗口", "dive.jpg", "由当前场景中的窗口推进到下一幅画面。", ["akit.tsx"]),
    ("信息动效", "数字与进度条", "metrics.jpg", "滚动数字并推进条形，突出数量和变化。", ["../demo/MetricsShot.tsx"]),
    ("转场", "章节转场", "chapter.jpg", "用色幕切换，引出下一章节。", ["../demo/ChapterShot.tsx"]),
]
EXTRAS = [
    ("入场与退场", "信息上浮", "模板的 G enter=\"info\"，结合纵向位移、透明度和清晰度。", ["motion.tsx"]),
    ("入场与退场", "小物件弹出", "模板的 G enter=\"pop\"，用于小物件亮相的轻微过冲。", ["motion.tsx"]),
    ("入场与退场", "硬换", "模板的 G enter=\"hard\"，到指定帧立即切换。", ["motion.tsx"]),
    ("运镜", "轻微慢漂", "模板的 slowDrift，落定后沿水平方向缓慢位移。", ["motion.tsx"]),
    ("镜头质感", "暗角与颗粒", "模板的 LensFx2，演示暗角、颗粒和边缘处理。", ["lens2.tsx"]),
]


def seed(root, upstream, demo, extras, reference, contact_sheet):
    source = "xiaopu-motion-generator · Remotion 模板"
    for name in ["动效", "音频/音效", "音频/配乐", "音频/人声", "字体", "图片与道具", "参考片与拆解", "规则与术语", "样片"]:
        (root / name).mkdir(parents=True, exist_ok=True)
    copy_new(upstream / "LICENSE", root / "规则与术语" / "原模板许可.txt")

    samples = root / "样片" / "Remotion 动效演示"
    samples.mkdir(parents=True, exist_ok=True)
    copy_new(demo / "remotion-demo.mp4", samples / "预览.mp4")
    copy_new(demo / "preview-cover.jpg", samples / "封面.jpg")
    shots = [
        {"name": effect[1], "start": n * 4, "end": (n + 1) * 4, "status": "rendered"}
        for n, effect in enumerate(OFFICIAL)
    ]
    package(samples, name="Remotion 动效演示", kind="video", category="样片", preview="预览.mp4",
            thumbnail="封面.jpg", description="原版模板实际渲染的 24 秒样片，共六个镜头。",
            source=source, demo=True, featured=True, shots=shots)

    for n, (group, name, cover, description, files) in enumerate(OFFICIAL):
        destination = root / "动效" / group / name
        destination.mkdir(parents=True, exist_ok=True)
        clip(demo / "remotion-demo.mp4", destination / "预览.mp4", n * 4, 4)
        copy_new(demo / cover, destination / "封面.jpg")
        for filename in files:
            copy_new(upstream / "template" / "src" / "kit" / filename, destination / Path(filename).name)
        write_new(destination / "说明.md", f"# {name}\n\n{description}\n\n源码来自原版 Remotion 工程。复用时请在完整模板工程中调用对应组件。\n")
        package(destination, name=name, kind="effect", category=f"动效 / {group}", preview="预览.mp4",
                thumbnail="封面.jpg", notes="说明.md", description=description, source=source,
                sourceTime=f"模板样片 {n * 4:02d}–{(n + 1) * 4:02d} 秒", license="源组件采用 MIT 许可。")

    for n, (group, name, description, files) in enumerate(EXTRAS):
        destination = root / "动效" / group / name
        destination.mkdir(parents=True, exist_ok=True)
        if extras:
            clip(extras, destination / "预览.mp4", n * 3, 3)
            frame(extras, destination / "封面.jpg", n * 3 + 1.7)
        for filename in files:
            copy_new(upstream / "template" / "src" / "kit" / filename, destination / Path(filename).name)
        write_new(destination / "说明.md", f"# {name}\n\n{description}\n\n预览调用原模板中已有的组件。\n")
        package(destination, name=name, kind="effect", category=f"动效 / {group}", preview="预览.mp4",
                thumbnail="封面.jpg", notes="说明.md", description=description, source=source,
                license="源组件采用 MIT 许可。")

    for audio in sorted((upstream / "template" / "public" / "sfx").glob("*.wav")):
        copy_new(audio, root / "音频" / "音效" / audio.name)
    for rule in sorted((upstream / "references").glob("*.md")):
        copy_new(rule, root / "规则与术语" / rule.name)
    copy_new(upstream / "template" / "src" / "kit" / "fonts.ts", root / "字体" / "模板字体清单.ts")
    for name in ("title.jpg", "ink.jpg", "layers.jpg", "dive.jpg", "metrics.jpg", "chapter.jpg"):
        copy_new(demo / name, root / "图片与道具" / name)

    if reference and reference.is_file():
        original = root / "参考片与拆解" / "小普 · Vibe Motion"
        original.mkdir(parents=True, exist_ok=True)
        copy_new(reference, original / "预览.mp4")
        frame(reference, original / "封面.jpg", 36)
        package(original, name="小普 · Vibe Motion", kind="video", category="参考片与拆解",
                preview="预览.mp4", thumbnail="封面.jpg",
                description="用户提供的参考片。用于研究拆片、素材整理和动效实现。", source="用户提供的本地参考视频")

        breakdown = root / "参考片与拆解" / "纵深拆层 · 02m15s"
        breakdown.mkdir(parents=True, exist_ok=True)
        clip(reference, breakdown / "预览.mp4", 135, 10)
        frame(reference, breakdown / "封面.jpg", 138)
        if contact_sheet:
            copy_new(contact_sheet, breakdown / "关键帧联系表.jpg")
        write_new(breakdown / "拆解.md", """# 纵深拆层

| 原片时间 | 观察 |
|---|---|
| 02:15–02:17.5 | 先展示完整画面，主体、文字和背景在同一个画面内。 |
| 约 02:17.5–02:17.9 | 画面增添纵深，多个平面拉开并可分别辨认。 |
| 约 02:18–02:25 | 停留在展开状态，口播开始解释各层。 |

可借鉴的表达顺序是先认出整体，再拆开看关系，最后留出读图时间。可用模板的 IsoStack 实现类似结构。缓动曲线和精确参数需要在你的项目里重新定。
""")
        package(breakdown, name="纵深拆层 · 参考镜头", kind="effect", category="参考片与拆解 / 运镜",
                preview="预览.mp4", thumbnail="封面.jpg", notes="拆解.md", source="用户提供的小普参考片",
                description="从参考片截出的 10 秒镜头，附时间点与拆解。", sourceTime="原片 02:15–02:25")

    print(f"Starter library ready: {root}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("root", "upstream", "demo"):
        parser.add_argument(name, type=Path)
    parser.add_argument("--extras", type=Path)
    parser.add_argument("--reference", type=Path)
    parser.add_argument("--contact-sheet", type=Path)
    args = parser.parse_args()
    seed(args.root, args.upstream, args.demo, args.extras, args.reference, args.contact_sheet)
