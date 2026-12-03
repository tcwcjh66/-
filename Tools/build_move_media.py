#!/usr/bin/env python3
"""生成动作库图片资产与 Swift 映射。

数据源：yuhonas/free-exercise-db（Public Domain / Unlicense）。
每张原图做方形裁切 + 双色调（深紫阴影 / 粉白高光），统一成 App 的视觉语言。
输出：
  App/Assets.xcassets/MoveMedia/mv_XX_0.imageset/0.jpg
  App/Assets.xcassets/MoveMedia/mv_XX_1.imageset/0.jpg
  App/Data/MoveMedia.swift
"""
import json
import os
import re
import sys
import urllib.request
from pathlib import Path

import numpy as np
from PIL import Image, ImageEnhance, ImageOps

ROOT = Path(__file__).resolve().parent.parent
CACHE = ROOT / "Tools" / ".cache" / "free-exercise-db"
ASSETS = ROOT / "App" / "Assets.xcassets" / "MoveMedia"
SWIFT = ROOT / "App" / "Data" / "MoveMedia.swift"

# 88 个中文动作 → free-exercise-db 的英文条目
MAPPING = {
"杠铃平板卧推": "Barbell Bench Press - Medium Grip",
"上斜杠铃卧推": "Barbell Incline Bench Press - Medium Grip",
"哑铃上斜卧推": "Incline Dumbbell Press",
"下斜卧推": "Decline Barbell Bench Press",
"哑铃平板飞鸟": "Dumbbell Flyes",
"绳索夹胸": "Cable Crossover",
"器械推胸": "Machine Bench Press",
"俯卧撑": "Push-Ups With Feet Elevated",
"双杠臂屈伸": "Dips - Chest Version",
"窄距卧推": "Close-Grip Barbell Bench Press",
"哑铃仰卧上拉": "Bent-Arm Dumbbell Pullover",
"地板卧推": "Floor Press",
"弹力带夹胸": "Bench Press - With Bands",
"硬拉": "Barbell Deadlift",
"罗马尼亚硬拉": "Romanian Deadlift",
"引体向上": "Pullups",
"宽握引体": "Wide-Grip Rear Pull-Up",
"高位下拉": "Wide-Grip Lat Pulldown",
"杠铃划船": "Bent Over Barbell Row",
"单臂哑铃划船": "One-Arm Dumbbell Row",
"T 杠划船": "T-Bar Row with Handle",
"坐姿绳索划船": "Seated Cable Rows",
"直臂下压": "Straight-Arm Pulldown",
"面拉": "Face Pull",
"山羊挺身": "Hyperextensions (Back Extensions)",
"杠铃耸肩": "Barbell Shrug",
"反向飞鸟": "Reverse Flyes",
"杠铃深蹲": "Barbell Squat",
"高脚杯深蹲": "Goblet Squat",
"保加利亚分腿蹲": "Elevated Back Lunge",
"腿举": "Leg Press",
"腿屈伸": "Leg Extensions",
"腿弯举": "Lying Leg Curls",
"站姿提踵": "Standing Calf Raises",
"坐姿提踵": "Seated Calf Raise",
"臀桥": "Butt Lift (Bridge)",
"杠铃臀推": "Barbell Hip Thrust",
"箭步蹲": "Dumbbell Lunges",
"登台阶": "Step-up with Knee Raise",
"相扑硬拉": "Sumo Deadlift",
"髋外展": "Thigh Abductor",
"靠墙静蹲": "Bodyweight Squat",
"哑铃肩上推举": "Dumbbell Shoulder Press",
"杠铃推举": "Standing Military Press",
"侧平举": "Side Lateral Raise",
"绳索侧平举": "Cable Seated Lateral Raise",
"前平举": "Front Dumbbell Raise",
"俯身反向飞鸟": "Reverse Flyes",
"阿诺德推举": "Arnold Dumbbell Press",
"器械肩推": "Machine Shoulder (Military) Press",
"直立划船": "Upright Barbell Row",
"Y 字举": "Reverse Flyes With External Rotation",
"倒立撑": "Handstand Push-Ups",
"哑铃耸肩": "Dumbbell Shrug",
"哑铃二头弯举": "Dumbbell Bicep Curl",
"杠铃弯举": "Barbell Curl",
"锤式弯举": "Hammer Curls",
"牧师椅弯举": "Preacher Curl",
"集中弯举": "Concentration Curls",
"斜托弯举": "Incline Dumbbell Curl",
"绳索下压": "Triceps Pushdown - Rope Attachment",
"仰卧臂屈伸": "EZ-Bar Skullcrusher",
"过顶臂屈伸": "Standing Dumbbell Triceps Extension",
"窄距俯卧撑": "Push-Ups - Close Triceps Position",
"腕弯举": "Palms-Up Dumbbell Wrist Curl Over A Bench",
"反握弯举": "Reverse Barbell Curl",
"平板支撑": "Plank",
"侧平板": "Side Bridge",
"卷腹": "Crunches",
"悬垂举腿": "Hanging Leg Raise",
"仰卧举腿": "Flat Bench Lying Leg Raise",
"死虫": "Dead Bug",
"鸟狗": "Superman",
"健腹轮": "Ab Roller",
"俄罗斯转体": "Russian Twist",
"登山跑": "Mountain Climbers",
"Pallof 推": "Pallof Press",
"负重体前屈": "Good Morning",
"空中蹬自行车": "Air Bike",
"反向卷腹": "Reverse Crunch",
"V 字两头起": "Jackknife Sit-Up",
"仰卧起坐": "Sit-Up",
"触踝卷腹": "Alternate Heel Touchers",
"剪刀腿": "Scissor Kick",
"悬垂抬膝": "Hanging Leg Raise",
"绳索跪姿卷腹": "Cable Crunch",
"负重侧屈": "Dumbbell Side Bend",
"龙旗": "Hanging Pike",
}

APPROXIMATE = {"鸟狗", "龙旗", "靠墙静蹲", "Y 字举", "保加利亚分腿蹲"}

MUSCLE_CN = {
    "abdominals": "腹直肌",
    "abductors": "臀中肌",
    "adductors": "内收肌",
    "biceps": "肱二头肌",
    "calves": "小腿",
    "chest": "胸大肌",
    "forearms": "前臂",
    "glutes": "臀大肌",
    "hamstrings": "腘绳肌",
    "lats": "背阔肌",
    "lower back": "竖脊肌",
    "middle back": "中背",
    "quadriceps": "股四头肌",
    "shoulders": "三角肌",
    "traps": "斜方肌",
    "triceps": "肱三头肌",
}


def all_moves():
    text = (ROOT / "App" / "Data" / "Library.swift").read_text(encoding="utf-8")
    text = text.split("let planTemplates")[0]
    return re.findall(r'MoveItem\(name: "([^"]+)"', text)


def exercise_db():
    CACHE.mkdir(parents=True, exist_ok=True)
    cache = CACHE / "exercises.json"
    if not cache.exists():
        url = "https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/dist/exercises.json"
        urllib.request.urlretrieve(url, cache)
    return json.loads(cache.read_text(encoding="utf-8"))


def download(url: str, dst: Path):
    if dst.exists() and dst.stat().st_size > 4000:
        return
    dst.parent.mkdir(parents=True, exist_ok=True)
    urllib.request.urlretrieve(url, dst)


def duotone(src: Path, dst: Path, size=720):
    im = Image.open(src).convert("RGB")
    s = min(im.size)
    im = ImageOps.fit(im, (s, s), method=Image.LANCZOS, centering=(0.5, 0.44))
    g = ImageOps.autocontrast(ImageOps.grayscale(im), cutoff=0.6)
    g = ImageEnhance.Contrast(g).enhance(1.16)
    arr = np.asarray(g, dtype=np.float32) / 255.0

    # 边缘轻微压暗，主体更聚焦；中间调保持通透
    yy, xx = np.mgrid[0:arr.shape[0], 0:arr.shape[1]]
    cx = cy = (arr.shape[0] - 1) / 2
    r = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / (arr.shape[0] * 0.72)
    vignette = np.clip(1.0 - 0.22 * np.clip(r - 0.45, 0, None), 0.72, 1.0)
    arr = np.clip(arr * vignette, 0, 1)

    lo = np.array([30, 16, 48], dtype=np.float32)       # 深紫阴影
    hi = np.array([255, 235, 247], dtype=np.float32)    # 粉白高光
    out = (lo[None, None, :] + (hi - lo)[None, None, :] * arr[:, :, None]).astype(np.uint8)
    Image.fromarray(out).resize((size, size), Image.LANCZOS).save(dst, quality=70, optimize=True)


def write_contents(folder: Path):
    folder.mkdir(parents=True, exist_ok=True)
    payload = {
        "images": [
            {"filename": "0.jpg", "idiom": "universal", "scale": "1x"},
            {"idiom": "universal", "scale": "2x"},
            {"idiom": "universal", "scale": "3x"},
        ],
        "info": {"author": "xcode", "version": 1},
    }
    (folder / "Contents.json").write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")


def swift_escape(s: str) -> str:
    return s.replace("\\", "\\\\").replace('"', '\\"')


def main():
    moves = all_moves()
    if len(moves) != 88:
        raise SystemExit(f"期望 88 个动作，实际 {len(moves)}")
    missing = [n for n in moves if n not in MAPPING]
    if missing:
        raise SystemExit(f"缺少映射: {missing}")

    db = exercise_db()
    by_name = {e["name"]: e for e in db}
    bad = [v for v in MAPPING.values() if v not in by_name]
    if bad:
        raise SystemExit(f"数据源缺少条目: {bad}")

    ASSETS.mkdir(parents=True, exist_ok=True)
    (ASSETS / "Contents.json").write_text(
        json.dumps({"info": {"author": "xcode", "version": 1},
                    "properties": {"provides-namespace": False}}, indent=2) + "\n",
        encoding="utf-8",
    )

    rows = []
    total_bytes = 0
    for idx, name in enumerate(moves, start=1):
        ex = by_name[MAPPING[name]]
        images = ex.get("images", [])[:2]
        if len(images) < 2:
            images = images * 2
        asset_names = []
        for frame, rel in enumerate(images):
            src = CACHE / "images" / rel.replace("/", "__")
            download(
                "https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/" + rel,
                src,
            )
            asset = f"mv_{idx:02d}_{frame}"
            folder = ASSETS / f"{asset}.imageset"
            write_contents(folder)
            duotone(src, folder / "0.jpg")
            total_bytes += (folder / "0.jpg").stat().st_size
            asset_names.append(asset)

        primary = [MUSCLE_CN.get(m, m) for m in ex.get("primaryMuscles", [])]
        secondary = [MUSCLE_CN.get(m, m) for m in ex.get("secondaryMuscles", [])]
        rows.append((name, asset_names[0], asset_names[1], primary, secondary))
        print(f"[{idx:02d}/88] {name} → {MAPPING[name]} ({total_bytes/1024/1024:.1f} MB)")

    lines = [
        "import Foundation",
        "",
        "// 动作图示：free-exercise-db（Public Domain / Unlicense），",
        "// 已统一做方形裁切与深紫/粉白双色调处理；起始帧 + 发力帧用于自动演示。",
        "",
        "struct MoveMedia: Hashable {",
        "    let startAsset: String",
        "    let endAsset: String",
        "    let primary: [String]",
        "    let secondary: [String]",
        "    /// 公开库里没有完全对应素材，当前是近似示意；UI 会标出来。",
        "    var approximate: Bool = false",
        "",
        "    var code: String { String(startAsset.prefix(5)) }",
        "}",
        "",
        "enum MoveMediaLibrary {",
        "    static let all: [String: MoveMedia] = [",
    ]
    for name, start, end, primary, secondary in rows:
        p = ", ".join(f'"{swift_escape(x)}"' for x in primary)
        s = ", ".join(f'"{swift_escape(x)}"' for x in secondary)
        approx = ", approximate: true" if name in APPROXIMATE else ""
        lines.append(
            f'        "{swift_escape(name)}": MoveMedia(startAsset: "{start}", endAsset: "{end}", '
            f"primary: [{p}], secondary: [{s}]{approx}),"
        )
    lines += [
        "    ]",
        "",
        "    static func media(for name: String) -> MoveMedia? { all[name] }",
        "    static func hasMedia(_ name: String) -> Bool { all[name] != nil }",
        "    static func code(for name: String) -> String? { all[name]?.code }",
        "    static func name(forCode code: String) -> String? {",
        "        all.first(where: { $0.value.code == code })?.key",
        "    }",
        "}",
        "",
    ]
    SWIFT.write_text("\n".join(lines), encoding="utf-8")
    print(f"\n完成：88 个动作 / 176 张图 / {total_bytes/1024/1024:.1f} MB")
    print(f"Swift: {SWIFT}")


if __name__ == "__main__":
    main()
