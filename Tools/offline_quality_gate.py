#!/usr/bin/env python3
"""Persist 离线质量门禁：版本一致、Swift 语法、Shell、YAML、迁移夹具校验和。
无 Xcode 的 Linux 环境也能跑，CI 上自动用 xcodebuild/swiftc 做语法兜底。
"""
import argparse
import hashlib
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def fail(msg, errors):
    errors.append(msg)


def check_version(errors):
    ver = (ROOT / "VERSION").read_text().strip()
    if not re.fullmatch(r"\d+\.\d+", ver):
        fail(f"VERSION 格式异常: {ver!r}", errors)
    project = (ROOT / "project.yml").read_text()
    ms = re.findall(r'MARKETING_VERSION:\s*"([^"]+)"', project)
    if ms != [ver]:
        fail(f"project.yml MARKETING_VERSION {ms} != VERSION {ver}", errors)
    wf = (ROOT / ".github/workflows/build-ipa.yml").read_text()
    wv = re.findall(r"MARKETING_VERSION=([0-9.]+)", wf)
    if not wv or any(v != ver for v in wv):
        fail(f"workflow MARKETING_VERSION {wv} 与 VERSION {ver} 不一致", errors)
    changelog = (ROOT / "App/Pages/ChangeLogSheet.swift").read_text()
    if f'version: "{ver}"' not in changelog[:1200]:
        fail(f"ChangeLogSheet 顶部缺少 {ver} 版本条目", errors)
    return ver


def check_yaml(errors):
    try:
        import yaml  # type: ignore
    except Exception:
        print("[skip] PyYAML 未安装，跳过 YAML 深度解析（CI 由 xcodebuild 兜底）")
        return
    for rel in ["project.yml", ".github/workflows/build-ipa.yml"]:
        try:
            yaml.safe_load((ROOT / rel).read_text())
        except Exception as e:
            fail(f"YAML 解析失败 {rel}: {e}", errors)


def check_shell(errors):
    for sh in sorted((ROOT / "Tools").glob("*.sh")):
        r = subprocess.run(["bash", "-n", str(sh)], capture_output=True, text=True)
        if r.returncode != 0:
            fail(f"bash -n 失败 {sh.name}: {r.stderr.strip()}", errors)


def check_git(errors):
    if not (ROOT / ".git").exists():
        return
    r = subprocess.run(["git", "-C", str(ROOT), "diff", "--check"], capture_output=True, text=True)
    if r.returncode != 0:
        fail(f"git diff --check 失败:\n{r.stdout}{r.stderr}", errors)


def check_tests_sources(errors):
    project = (ROOT / "project.yml").read_text()
    block = project.split("TianCaiWeiTests:", 1)[-1]
    for rel in ["App/Services/TWMuscleBalance.swift", "App/Services/TWPlanShare.swift",
                "App/Services/TWTrainingInsights.swift",
                "App/Services/TWPlanFlow.swift",
                "App/Services/TWLifestyleInsights.swift",
                "App/Services/TWTrainingMaintenance.swift"]:
        if rel not in block:
            fail(f"TianCaiWeiTests 缺少被测源文件: {rel}", errors)


def swift_files():
    files = []
    for d in ["App", "Shared", "Widget", "WatchApp", "Tests", "UITests"]:
        base = ROOT / d
        if base.exists():
            files.extend(sorted(base.rglob("*.swift")))
    return files


def check_swift_syntax(errors, skip=False):
    files = swift_files()
    if not files:
        fail("没有找到任何 Swift 源文件", errors)
        return
    if skip:
        print("[skip] 已按参数跳过 Swift 语法检查")
        return
    try:
        from tree_sitter import Language, Parser
        import tree_sitter_swift  # type: ignore
        parser = Parser(Language(tree_sitter_swift.language()))
        bad = []
        for f in files:
            tree = parser.parse(f.read_bytes())
            if tree.root_node.has_error:
                bad.append(str(f.relative_to(ROOT)))
        if bad:
            fail(f"Swift 语法树含错误（{len(bad)} 个）: {bad[:12]}", errors)
        else:
            print(f"[ok] tree-sitter Swift 语法扫描通过：{len(files)} 个文件")
        return
    except Exception as e:
        print(f"[info] tree-sitter 不可用（{e}），尝试 swiftc -parse")
    swiftc = shutil.which("swiftc")
    if not swiftc:
        try:
            p = subprocess.run(["xcrun", "--find", "swiftc"], capture_output=True, text=True)
            if p.returncode == 0:
                swiftc = p.stdout.strip()
        except Exception:
            pass
    if not swiftc:
        fail("没有可用的 Swift 语法解析器（请安装 tree-sitter-swift 或在 macOS 上运行）", errors)
        return
    for f in files:
        r = subprocess.run([swiftc, "-parse", str(f)], capture_output=True, text=True)
        if r.returncode != 0:
            fail(f"swiftc -parse 失败 {f.relative_to(ROOT)}: {r.stderr.strip()[:240]}", errors)
            break


def backup_digest(root):
    copy = dict(root)
    copy.pop("checksum", None)
    raw = json.dumps(copy, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()


def check_fixtures(errors):
    fdir = ROOT / "Tests/Fixtures"
    files = sorted(fdir.glob("backup_v*.json")) if fdir.exists() else []
    if not files:
        fail("缺少 Tests/Fixtures/backup_v*.json 迁移回归夹具", errors)
        return
    schemas = set()
    for f in files:
        try:
            root = json.loads(f.read_text())
        except Exception as e:
            fail(f"夹具 JSON 解析失败 {f.name}: {e}", errors)
            continue
        schemas.add(root.get("schemaVersion"))
        if "Persist" not in str(root.get("app", "")):
            fail(f"夹具 app 标识不对 {f.name}", errors)
        if root.get("schemaVersion", 1) >= 3 or "checksum" in root:
            actual = backup_digest(root)
            if root.get("checksum") != actual:
                fail(f"夹具 checksum 不一致 {f.name}: 存 {root.get('checksum')} 算 {actual}", errors)
    if not {1, 2, 3}.issubset(schemas):
        fail(f"迁移夹具应覆盖 schema 1/2/3，当前 {sorted(x for x in schemas if x is not None)}", errors)
    else:
        print(f"[ok] 迁移夹具覆盖 schema 1/2/3：{len(files)} 个文件，checksum 校验通过")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--skip-syntax", action="store_true")
    args = ap.parse_args()
    errors = []
    ver = check_version(errors)
    check_yaml(errors)
    check_shell(errors)
    check_git(errors)
    check_tests_sources(errors)
    check_fixtures(errors)
    check_swift_syntax(errors, args.skip_syntax)
    if errors:
        print("\n❌ 离线质量门禁未通过：")
        for e in errors:
            print("  -", e)
        return 1
    print(f"\n✅ 离线质量门禁通过（目标版本 {ver}）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
