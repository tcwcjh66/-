#!/usr/bin/env python3
"""生成 App 图标（Light / Dark / Tinted 三份 1024x1024）。

不依赖设计软件：4 倍超采样 + 矢量化绘制，弧形端头是真正的圆头（用「到端点的距离」
当遮罩，而不是画 arc 再补圆点），缩到 60pt 上边缘也是干净的。

跑法：
    python Tools/make-icon.py

输出覆盖 App/Assets.xcassets/AppIcon.appiconset/AppIcon-{Light,Dark,Tinted}.png。
iOS 的 1024 图标必须不透明，所以最后统一去掉 alpha 通道。
"""

from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

S = 4096                      # 超采样画布
OUT = 1024                    # 最终尺寸
CX = CY = S / 2.0
R = S * 0.300                 # 环的中径
HALFW = S * 0.054             # 环的半宽（笔画 ≈ 10.8% 画布）
A0 = np.deg2rad(-52.0)        # 起点：右上
SWEEP = np.deg2rad(282.0)     # 顺时针扫 282°，顶部留 78° 开口
AA = 1.6                      # 抗锯齿宽度（超采样像素）

RECIPES = {
    "Light": {
        "bg": [(0.0, (0.976, 0.965, 0.949)), (1.0, (0.937, 0.929, 0.965))],
        # 纸白背景 + 紫 → 品红 → 赭橙；白底上必须压深，否则缩小后整圈发灰
        "ring": [(0.0, (0.322, 0.145, 0.760)), (0.55, (0.812, 0.153, 0.478)), (1.0, (0.760, 0.300, 0.020))],
        "glow": [(0.0, (0.545, 0.361, 0.965)), (1.0, (0.984, 0.600, 0.141))],
        "glow_alpha": 0.22,
        "glow_blur": 150,
        "guide": 0.055,
    },
    "Dark": {
        "bg": [(0.0, (0.086, 0.078, 0.125)), (1.0, (0.043, 0.063, 0.075))],
        # 暗底上把三色提亮，缩到 60pt 才不发糊
        "ring": [(0.0, (0.769, 0.710, 0.988)), (0.55, (0.956, 0.447, 0.714)), (1.0, (0.984, 0.749, 0.141))],
        "glow": [(0.0, (0.545, 0.361, 0.965)), (1.0, (0.204, 0.827, 0.600))],
        "glow_alpha": 0.30,
        "glow_blur": 170,
        "guide": 0.085,
    },
    "Tinted": {
        # 系统会按亮度重新上色，这里只交一张中性灰
        "bg": [(0.0, (0.290, 0.290, 0.302)), (1.0, (0.216, 0.216, 0.227))],
        "ring": [(0.0, (0.973, 0.973, 0.984)), (1.0, (0.878, 0.878, 0.898))],
        "glow": [(0.0, (0.600, 0.600, 0.620)), (1.0, (0.600, 0.600, 0.620))],
        "glow_alpha": 0.16,
        "glow_blur": 150,
        "guide": 0.06,
    },
}


def vertical_gradient(stops):
    """stops = [(位置, (r,g,b)), ...] → (S,S,3)"""
    ys = np.linspace(0.0, 1.0, S, dtype=np.float32)
    out = np.zeros((S, 3), dtype=np.float32)
    for i in range(len(stops) - 1):
        p0, c0 = stops[i]
        p1, c1 = stops[i + 1]
        c0 = np.array(c0, dtype=np.float32)
        c1 = np.array(c1, dtype=np.float32)
        seg = (ys >= p0) & (ys <= p1)
        if not seg.any():
            continue
        t = ((ys[seg] - p0) / max(p1 - p0, 1e-6))[:, None]
        out[seg] = c0 + (c1 - c0) * t
    # 两端夹住
    out[ys < stops[0][0]] = np.array(stops[0][1], dtype=np.float32)
    out[ys > stops[-1][0]] = np.array(stops[-1][1], dtype=np.float32)
    return np.repeat(out[:, None, :], S, axis=1).astype(np.float32)


def diagonal_gradient(stops):
    """左上 → 右下 的三段渐变，铺满画布"""
    xs = np.linspace(0.0, 1.0, S, dtype=np.float32)
    ys = np.linspace(0.0, 1.0, S, dtype=np.float32)[:, None]
    t = np.clip((xs[None, :] * 0.42 + ys * 0.58), 0.0, 1.0).astype(np.float32)
    out = np.zeros((S, S, 3), dtype=np.float32)
    for i in range(len(stops) - 1):
        p0, c0 = stops[i]
        p1, c1 = stops[i + 1]
        c0 = np.array(c0, dtype=np.float32)
        c1 = np.array(c1, dtype=np.float32)
        seg = (t >= p0) & (t <= p1)
        k = ((t[seg] - p0) / max(p1 - p0, 1e-6))[:, None]
        out[seg] = c0 + (c1 - c0) * k
    out[t < stops[0][0]] = np.array(stops[0][1], dtype=np.float32)
    out[t > stops[-1][0]] = np.array(stops[-1][1], dtype=np.float32)
    return out


def ring_alpha():
    """圆头弧线的遮罩：弧身按 |r-R| 算厚度，弧外按「到两个端点的距离」算"""
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    dx = xx - CX
    dy = yy - CY
    r = np.hypot(dx, dy)
    theta = np.arctan2(dy, dx)

    # 归一化到 [0, 2π) 后相对起点的角度
    d = np.mod(theta - A0, 2 * np.pi)
    inside = d <= SWEEP
    body = HALFW - np.abs(r - R)
    body = np.where(inside, body, -1e9)

    p0x, p0y = CX + R * np.cos(A0), CY + R * np.sin(A0)
    p1x = CX + R * np.cos(A0 + SWEEP)
    p1y = CY + R * np.sin(A0 + SWEEP)
    cap = HALFW - np.minimum(np.hypot(xx - p0x, yy - p0y), np.hypot(xx - p1x, yy - p1y))

    m = np.maximum(body, cap)
    return np.clip(m / AA, 0.0, 1.0).astype(np.float32)


def guide_alpha():
    """一圈极淡的引导环，提示这东西是一圈一圈的，不是一根水管"""
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    r = np.hypot(xx - CX, yy - CY)
    width = S * 0.0035
    m = width - np.abs(r - R * 0.70)
    return np.clip(m / AA, 0.0, 1.0).astype(np.float32)


def blur(mask, radius):
    img = Image.fromarray((np.clip(mask, 0, 1) * 255).astype(np.uint8), mode="L")
    img = img.filter(ImageFilter.GaussianBlur(radius))
    return np.asarray(img, dtype=np.float32) / 255.0


def build(name, cfg):
    bg = vertical_gradient(cfg["bg"])

    # 背景辉光：左上紫、右下主色，跟 App 里那块极光背景同源
    glow_mask = np.zeros((S, S), dtype=np.float32)
    for (gx, gy, gr) in [(0.16, 0.18, 0.58), (0.804, 0.822, 0.50)]:
        yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
        d = np.hypot(xx / S - gx, yy / S - gy) / gr
        glow_mask = np.maximum(glow_mask, np.clip(1.0 - d, 0.0, 1.0) ** 2.3)
    glow_mask = blur(glow_mask, cfg["glow_blur"]) * cfg["glow_alpha"]
    glow_col = diagonal_gradient(cfg["glow"])
    out = bg * (1.0 - glow_mask[..., None]) + glow_col * glow_mask[..., None]

    # 引导环
    ga = guide_alpha() * cfg["guide"]
    guide_col = np.array(cfg["ring"][0][1], dtype=np.float32)
    out = out * (1.0 - ga[..., None]) + guide_col * ga[..., None]

    # 弧线本体：先铺一层模糊，再压硬的，形成一点内发光
    m = ring_alpha()
    halo = blur(m, 26) * 0.35
    ring_col = diagonal_gradient(cfg["ring"])
    out = out * (1.0 - halo[..., None]) + ring_col * halo[..., None]
    out = out * (1.0 - m[..., None]) + ring_col * m[..., None]

    img = Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), mode="RGB")
    return img.resize((OUT, OUT), Image.LANCZOS)


def main():
    here = Path(__file__).resolve().parent.parent
    dest = here / "App" / "Assets.xcassets" / "AppIcon.appiconset"
    dest.mkdir(parents=True, exist_ok=True)
    for name, cfg in RECIPES.items():
        img = build(name, cfg)
        path = dest / f"AppIcon-{name}.png"
        img.save(path, "PNG", optimize=True)
        print(f"{path.name}: {path.stat().st_size / 1024:.0f} KB")

    # 手表图标：watchOS 10 起只收一张 1024（universal / watchos）。
    # 用 Dark 那套——手表桌面是黑的，纸白那张在上面像块补丁；
    # 而手表 App 本身就是深色渐变，图标跟界面对得上。
    watch = here / "WatchApp" / "Assets.xcassets" / "AppIcon.appiconset"
    watch.mkdir(parents=True, exist_ok=True)
    img = build("watch", RECIPES["Dark"])
    path = watch / "AppIcon-1024.png"
    img.save(path, "PNG", optimize=True)
    print(f"watch {path.name}: {path.stat().st_size / 1024:.0f} KB")


if __name__ == "__main__":
    main()