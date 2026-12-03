#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""出包自检：把 ipa 拆开逐项检查，问题在哪一行就说哪一行。

用法：
    python3 scripts/verify-ipa.py TianCaiWei-unsigned.ipa

退出码 0 = 全过（可能有几条 WARN 提醒）；1 = 有 FAIL，别发出去。

为什么要有这个脚本：3.75 那个包带着四个 P0 出厂——小组件版本号停在 1.0、
手表是上一轮构建、三个 bundle 都没有隐私清单、手表包里没有图标。
这四件事全都能静态查出来，没有一项需要真机。既然能查，就别靠人去记。
"""

import plistlib
import struct
import sys
import zipfile
from pathlib import Path

FAIL = 0
WARN = 0
LINES = []


def add(level, msg):
    global FAIL, WARN
    if level == "FAIL":
        FAIL += 1
    elif level == "WARN":
        WARN += 1
    LINES.append((level, msg))


def human(n):
    for unit in ("B", "KB", "MB", "GB"):
        if n < 1024 or unit == "GB":
            return f"{n:.1f} {unit}" if unit != "B" else f"{n} B"
        n /= 1024.0


# ---------------------------------------------------------------- Mach-O

LC_SYMTAB = 0x2
LC_BUILD_VERSION = 0x32
LC_VERSION_MIN_IPHONEOS = 0x25
LC_ENCRYPTION_INFO_64 = 0x2C


def macho_info(data):
    """返回 dict：arch、cputype、strsize、filesize、minos；解析不了返回 None"""
    if len(data) < 32:
        return None

    magic = struct.unpack(">I", data[:4])[0]
    off = 0
    # FAT 头：大端 magic，后有 nfat 个 (cputype, cpusubtype, offset, size, align)
    if magic in (0xCAFEBABE, 0xCAFEBABF):
        is64 = magic == 0xCAFEBABF
        nfat = struct.unpack(">I", data[4:8])[0]
        step = 32 if is64 else 20
        best = None
        for i in range(min(nfat, 16)):
            base = 8 + i * step
            if base + step > len(data):
                break
            if is64:
                _, _, s_off, s_size = struct.unpack(">IIQQ", data[base:base + 24])
            else:
                s_off, s_size, _ = struct.unpack(">III", data[base + 8:base + 20])
            if s_size and (best is None or s_size > best[1]):
                best = (s_off, s_size)
        if not best:
            return None
        off = best[0]
        if off + 32 > len(data):
            return None
        data = data[off:off + best[1]]

    m = struct.unpack("<I", data[:4])[0]
    if m not in (0xFEEDFACF, 0xFEEDFACE):
        return None
    is64 = m == 0xFEEDFACF

    cputype = struct.unpack("<I", data[4:8])[0]
    ncmds = struct.unpack("<I", data[16:20])[0]
    head = 32 if is64 else 28
    p = head
    strsize = 0
    minos = None
    cryptid = 0
    for _ in range(ncmds):
        if p + 8 > len(data):
            break
        cmd, cmdsize = struct.unpack("<II", data[p:p + 8])
        if cmdsize < 8 or p + cmdsize > len(data):
            break
        if cmd == LC_SYMTAB and cmdsize >= 24:
            strsize = struct.unpack("<I", data[p + 16:p + 20])[0]
        elif cmd == LC_BUILD_VERSION and cmdsize >= 24:
            platform, minos_v = struct.unpack("<II", data[p + 8:p + 16])
            minos = (platform, minos_v)
        elif cmd == LC_VERSION_MIN_IPHONEOS and cmdsize >= 16:
            v = struct.unpack("<I", data[p + 8:p + 12])[0]
            minos = (2, v)
        elif cmd == LC_ENCRYPTION_INFO_64 and cmdsize >= 20:
            cryptid = struct.unpack("<I", data[p + 16:p + 20])[0]
        p += cmdsize

    arch = {0x0100000C: "arm64", 0x0200000C: "arm64e", 0x0000000C: "armv7"}.get(cputype, hex(cputype))
    return {
        "arch": arch,
        "strsize": strsize,
        "filesize": len(data),
        "minos": minos,
        "cryptid": cryptid,
    }


def fmt_minos(minos):
    if not minos:
        return "?"
    _, v = minos
    return f"{v >> 16}.{(v >> 8) & 0xFF}.{v & 0xFF}"


# ---------------------------------------------------------------- 主流程


def main(path):
    ipa = Path(path)
    if not ipa.is_file():
        print(f"找不到 {ipa}")
        return 1

    zf = zipfile.ZipFile(ipa)
    names = zf.namelist()
    total_raw = sum(i.file_size for i in zf.infolist())

    print(f"包：{ipa.name}")
    print(f"压缩后 {human(ipa.stat().st_size)} / 解压 {human(total_raw)} "
          f"（压缩率 {ipa.stat().st_size / max(total_raw, 1) * 100:.1f}%）")
    print()

    apps = sorted({n.split("/")[1] for n in names if n.startswith("Payload/") and n.count("/") >= 2})
    if len(apps) != 1:
        add("FAIL", f"Payload 下应当只有一个 .app，实际 {apps}")
        report()
        return 1
    app = apps[0]
    root = f"Payload/{app}/"

    # 各 bundle 的 Info.plist
    bundles = {}
    for n in names:
        if not n.endswith("/Info.plist"):
            continue
        d = n[: -len("Info.plist")]
        try:
            with zf.open(n) as f:
                info = plistlib.load(f)
        except Exception as e:  # noqa: BLE001
            add("FAIL", f"{d}Info.plist 读不出来：{e}")
            continue
        kind = "app"
        if d.startswith(root + "PlugIns/"):
            kind = "extension"
        elif d.startswith(root + "Watch/"):
            kind = "watch"
        bundles[d] = {"kind": kind, "info": info}

    # 1. 版本号一致性
    base = bundles.get(root)
    if not base:
        add("FAIL", "主 App 的 Info.plist 没找到")
        report()
        return 1
    v0 = base["info"].get("CFBundleShortVersionString")
    b0 = str(base["info"].get("CFBundleVersion"))
    print(f"主 App：{v0} ({b0})，最低 {base['info'].get('MinimumOSVersion')}，"
          f"SDK {base['info'].get('DTSDKName', '?')}")
    for d, b in bundles.items():
        if d == root:
            continue
        v = b["info"].get("CFBundleShortVersionString")
        bd = str(b["info"].get("CFBundleVersion"))
        label = d[len(root):].rstrip("/")
        if v != v0:
            add("FAIL", f"{label} 版本号 {v} ≠ 主 App {v0}（扩展版本不一致，上架会被拒）")
        if bd != b0:
            add("WARN", f"{label} 构建号 {bd} ≠ 主 App {b0}")
        fam = b["info"].get("UIDeviceFamily")
        print(f"  {label or '?'}：{v} ({bd})，设备族 {fam}")

    # 2. TWCommit 一致性
    c0 = base["info"].get("TWCommit")
    for d, b in bundles.items():
        c = b["info"].get("TWCommit")
        if c and c0 and c != c0:
            add("FAIL", f"{d[len(root):] or '主 App'} 的 TWCommit={c} 与主 App {c0} 不一致"
                        "（说明这个 bundle 是旧构建带进来的）")

    # 3. 隐私清单
    for d, b in bundles.items():
        if d + "PrivacyInfo.xcprivacy" not in names:
            add("FAIL", f"{d[len(root):] or '主 App'} 缺 PrivacyInfo.xcprivacy")

    # 4. 手表资源
    for d, b in bundles.items():
        if b["kind"] != "watch":
            continue
        has_asset = d + "Assets.car" in names
        has_icon = any(n.startswith(d) and n.endswith(".png") and "AppIcon" in n for n in names)
        if not has_asset and not has_icon:
            add("FAIL", "手表 bundle 里没有 Assets.car 也没有图标，装上去是灰方块")

    # 5. 符号表占比
    for d, b in bundles.items():
        exe = d + app.replace(".app", "")
        if d != root:
            exe = d + d.rstrip("/").split("/")[-1].replace(".appex", "").replace(".app", "")
        if exe not in names:
            continue
        data = zf.read(exe)
        m = macho_info(data)
        if not m:
            continue
        label = d[len(root):].rstrip("/") or "主 App"
        share = m["strsize"] / max(m["filesize"], 1) * 100
        extra = f"，{m['arch']}，最低 {fmt_minos(m['minos'])}"
        if m["cryptid"]:
            add("WARN", f"{label} 是加密二进制（cryptid={m['cryptid']}），可能装不上")
        # 阈值按体积分档：Swift 二进制的字符串表里还有必须留的全局符号名，
        # 小 bundle 比例天然就高（手表 strip 完也有 53%），拿同一个百分比要求它不公平。
        # 真正的信号是「大二进制却留着 40% 的符号」——那就是 Strip 阶段没跑。
        if m["filesize"] >= 6 * 1024 * 1024 and share > 30:
            add("FAIL", f"{label} 符号表占二进制 {share:.0f}%（{human(m['filesize'])} 里 "
                        f"{human(m['strsize'])}），Strip 没生效{extra}")
        elif m["filesize"] >= 2 * 1024 * 1024 and share > 30:
            add("WARN", f"{label} 符号表占 {share:.0f}%，还能再剥一些{extra}")
        else:
            print(f"  符号表：{label} {share:.0f}%{extra}")

    # 6. 资产占比
    sz = 0
    for i in zf.infolist():
        if i.filename.endswith("Assets.car"):
            sz += i.file_size
    if sz:
        share = sz / max(ipa.stat().st_size, 1) * 100
        msg = f"Assets.car 未压缩 {human(sz)}，占压缩后 ipa 的 {share:.0f}%"
        if share > 55:
            add("WARN", msg + "（图片是体积大头，pngquant 或转 jpg 还能再省 3-4 MB）")
        else:
            print("  " + msg)

    # 7. 目录结构提示
    for must in ("Watch/", "PlugIns/"):
        if root + must not in names and not any(n.startswith(root + must) for n in names):
            print(f"  提示：这个包不含 {must.rstrip('/')}（lite 构建或该扩展没编进去）")

    report()
    return 1 if FAIL else 0


def report():
    print()
    for level, msg in LINES:
        icon = {"FAIL": "✗", "WARN": "!"}.get(level, "·")
        print(f"  {icon} [{level}] {msg}")
    print()
    if FAIL:
        print(f"结论：{FAIL} 项不合格，{WARN} 项提醒 —— 这个包别发。")
    elif WARN:
        print(f"结论：全部通过，{WARN} 项提醒可以下次再收。")
    else:
        print("结论：全部通过。")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    sys.exit(main(sys.argv[1]))