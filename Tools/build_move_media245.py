#!/usr/bin/env python3
"""给 245 动作里最后 45 条补 free-exercise-db 实拍双帧（mv_201 – mv_245）。

数据源、裁切与双色调处理完全沿用 build_move_media.py，保证和前面 200 条一致。
输出：
  App/Assets.xcassets/MoveMedia/mv_2XX_{0,1}.imageset/0.jpg
  App/Data/MoveMedia245.swift
"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_move_media import (  # noqa: E402
    ASSETS, ROOT, MUSCLE_CN, download, duotone, exercise_db,
    swift_escape, write_contents,
)

CACHE = ROOT / "Tools" / ".cache" / "free-exercise-db"
PACK = ROOT / "App" / "Data" / "MovePack245.swift"
OUT = ROOT / "App" / "Data" / "MoveMedia245.swift"
FIRST_ID = 201

MAPPING245 = {
    "暂停上斜卧推": "Smith Machine Incline Bench Press",
    "窄距地板卧推": "Dumbbell Floor Press",
    "单臂绳索夹胸": "Single-Arm Cable Crossover",
    "上斜俯卧撑": "Incline Push-Up",
    "击掌俯卧撑": "Plyo Push-up",
    "弹力带下斜推胸": "Cross Over - With Bands",
    "哑铃仰卧飞鸟": "Decline Dumbbell Flyes",
    "胸支撑哑铃划船": "Dumbbell Incline Row",
    "单臂绳索直臂下压": "Cable Incline Pushdown",
    "宽握坐姿绳索划船": "Elevated Cable Rows",
    "反握引体": "Chin-Up",
    "史密斯划船": "Smith Machine Bent Over Row",
    "壶铃单臂划船": "One-Arm Kettlebell Row",
    "绳索耸肩": "Smith Machine Behind the Back Shrug",
    "俯身杠铃反向飞鸟": "Barbell Rear Delt Row",
    "暂停高脚杯深蹲": "Front Squats With Two Kettlebells",
    "单腿罗马尼亚硬拉": "Kettlebell One-Legged Deadlift",
    "窄距腿举": "Narrow Stance Leg Press",
    "史密斯反向箭步蹲": "Smith Single-Leg Split Squat",
    "哑铃侧抬腿": "Leg Lift",
    "单腿臀桥": "Single Leg Glute Bridge",
    "站姿腿弯举": "Standing Leg Curl",
    "坐姿腿弯举": "Seated Leg Curl",
    "单腿腿举提踵": "Calf Press",
    "弹力带侧向走": "Band Hip Adductions",
    "绳索俯身飞鸟": "Bent Over Low-Pulley Side Lateral",
    "单臂绳索侧平举": "Standing Low-Pulley Deltoid Raise",
    "器械侧平举": "Lateral Raise - With Bands",
    "哑铃交替推举": "Standing Alternating Dumbbell Press",
    "壶铃推举": "Two-Arm Kettlebell Military Press",
    "单臂器械肩推": "Leverage Shoulder Press",
    "俯身杠铃耸肩": "Snatch Shrug",
    "哑铃交替弯举": "Alternate Incline Dumbbell Curl",
    "牧师椅杠铃弯举": "Machine Preacher Curls",
    "直杆绳索弯举": "Lying Cable Curl",
    "仰卧杠铃臂屈伸": "Lying Close-Grip Barbell Triceps Extension Behind The Head",
    "单臂绳索过顶臂屈伸": "Cable One Arm Tricep Extension",
    "窄距杠铃卧推": "Smith Machine Close-Grip Bench Press",
    "反握绳索下压": "Reverse Grip Triceps Pushdown",
    "平板支撑交替抬腿": "Spider Crawl",
    "前臂侧支撑": "Side Jackknife",
    "药球砸地": "One-Arm Medicine Ball Slam",
    "农夫行走": "Farmer's Walk",
    "绳索站姿卷腹": "Standing Rope Crunch",
    "单臂农夫行走": "Rickshaw Carry",
}
APPROXIMATE = {"窄距地板卧推", "绳索耸肩", "暂停高脚杯深蹲", "绳索俯身飞鸟", "单臂绳索侧平举", "器械侧平举", "俯身杠铃耸肩", "哑铃交替弯举", "直杆绳索弯举", "平板支撑交替抬腿", "前臂侧支撑"}


def pack_moves():
    import re
    text = PACK.read_text(encoding="utf-8")
    return re.findall(r'MoveItem\(name: "([^"]+)"', text)


def main():
    moves = pack_moves()
    if len(moves) != 45:
        raise SystemExit(f"期望 45 个动作，实际 {len(moves)}")
    missing = [n for n in moves if n not in MAPPING245]
    extra = [n for n in MAPPING245 if n not in moves]
    if missing or extra:
        raise SystemExit(f"映射不匹配 missing={missing} extra={extra}")

    db = exercise_db()
    by_name = {e["name"]: e for e in db}
    bad = [v for v in MAPPING245.values() if v not in by_name]
    if bad:
        raise SystemExit(f"数据源缺少条目: {bad}")

    rows, total = [], 0
    for idx, name in enumerate(moves, start=FIRST_ID):
        ex = by_name[MAPPING245[name]]
        images = ex.get("images", [])[:2]
        if len(images) < 2:
            images = images * 2
        assets = []
        for frame, rel in enumerate(images):
            src = CACHE / "images" / rel.replace("/", "__")
            download(
                "https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/" + rel,
                src,
            )
            asset = f"mv_{idx}_{frame}"
            folder = ASSETS / f"{asset}.imageset"
            write_contents(folder)
            duotone(src, folder / "0.jpg")
            total += (folder / "0.jpg").stat().st_size
            assets.append(asset)
        prim = [MUSCLE_CN.get(m, m) for m in ex.get("primaryMuscles", [])]
        sec = [MUSCLE_CN.get(m, m) for m in ex.get("secondaryMuscles", [])]
        rows.append((name, assets[0], assets[1], prim, sec))
        print(f"[{idx}/245] {name} -> {MAPPING245[name]} ({total/1024/1024:.1f} MB)")

    lines = [
        "import Foundation",
        "",
        "/// 第三批 45 条动作的实拍双帧，来自 free-exercise-db，处理方式与前 200 条一致。",
        "/// 由 Tools/build_move_media245.py 生成，不要手改。",
        "let extraMoveMedia245: [String: MoveMedia] = [",
    ]
    for name, a0, a1, prim, sec in rows:
        p = ", ".join(f'"{swift_escape(x)}"' for x in prim)
        s = ", ".join(f'"{swift_escape(x)}"' for x in sec)
        approx = ", approximate: true" if name in APPROXIMATE else ""
        code = f"mv_{int(a0.split('_')[1]):03d}" if False else a0.rsplit("_", 1)[0]
        lines.append(
            f'    "{swift_escape(name)}": MoveMedia(startAsset: "{a0}", endAsset: "{a1}", '
            f'primary: [{p}], secondary: [{s}], approximate: {str(name in APPROXIMATE).lower()}, '
            f'codeOverride: "{code.replace("mv_0", "mv_").replace("mv_", "mv_")}"),'
        )
    lines += ["]", ""]
    OUT.write_text("\n".join(lines), encoding="utf-8")
    print(f"完成：45 个动作 / 90 张图 / {total/1024/1024:.1f} MB -> {OUT}")


if __name__ == "__main__":
    main()
