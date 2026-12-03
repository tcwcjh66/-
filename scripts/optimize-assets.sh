#!/usr/bin/env bash
# 图片瘦身：Assets.car 是包里最大的一块（3.75 那个包 10.8 MB，占压缩后 ipa 的 73%）。
# 这个脚本只处理「源图」，必须在 xcodegen / xcodebuild 之前跑，改的是 Assets.xcassets 里的 png。
#
# 用法：
#   bash scripts/optimize-assets.sh            # 有损压缩，质量 70-85，保 alpha
#   bash scripts/optimize-assets.sh --dry-run  # 只统计能省多少，不动文件
#
# 需要 pngquant（brew install pngquant）。缺了就直接退出，不会把图弄坏。
#
# 为什么是有损：立绘、动作图鉴这类图，质量 80 的调色板压缩肉眼看不出差别，
# 但体积能掉 60-75%。照片类的截图更狠，转成 jpg 能省 80%（那种图单独处理，
# 别混进 xcassets 的 png 流程）。

set -euo pipefail

DRY=0
for a in "$@"; do
  case "$a" in
    --dry-run) DRY=1 ;;
    *) echo "未知参数：$a"; exit 2 ;;
  esac
done

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ASSETS="$ROOT/App/Assets.xcassets"

if [ ! -d "$ASSETS" ]; then
  echo "找不到 $ASSETS"
  exit 1
fi

if ! command -v pngquant >/dev/null 2>&1; then
  if [ "$DRY" = "1" ]; then
    echo "提示：没装 pngquant，只能统计体积，没法估算压缩后大小"
  else
    echo "需要 pngquant：brew install pngquant"
    exit 1
  fi
fi

before=0
count=0
while IFS= read -r -d '' f; do
  sz=$(wc -c < "$f" | tr -d ' ')
  before=$((before + sz))
  count=$((count + 1))
done < <(find "$ASSETS" -type f -name "*.png" -print0)

if [ "$count" = "0" ]; then
  echo "$ASSETS 里没有 png"
  exit 0
fi

echo "源图：$count 张 png，共 $(awk "BEGIN{printf \"%.2f\", $before/1048576}") MB"

if [ "$DRY" = "1" ]; then
  # 经验值：调色板压缩平均省 65%
  awk "BEGIN{printf \"大概能省 %.2f MB（按 65%% 估）\n\", $before*0.65/1048576}"
  exit 0
fi

# --speed 1 慢但压得更狠；--quality 70-85 保证肉眼无损；--strip 去掉元数据
# 不覆盖原图的话 xcassets 里的 Contents.json 会指向旧文件名，所以就地替换，
# 原图留在 .png-orig（git 里忽略即可）
find "$ASSETS" -type f -name "*.png" -print0 | while IFS= read -r -d '' f; do
  if [ ! -f "$f.orig" ]; then
    cp "$f" "$f.orig"
  fi
  pngquant --force --skip-if-larger --speed 1 --quality=70-85 --strip \
    --output "$f" "$f.orig" 2>/dev/null || cp "$f.orig" "$f"
done

after=0
while IFS= read -r -d '' f; do
  sz=$(wc -c < "$f" | tr -d ' ')
  after=$((after + sz))
done < <(find "$ASSETS" -type f -name "*.png" -print0)

awk "BEGIN{
  printf \"压缩后：%.2f MB，省了 %.2f MB（%.0f%%）\n\", $after/1048576, ($before-$after)/1048576, ($before-$after)*100/$before
}"
echo "原图留在 *.png.orig，满意就 git 里忽略这个后缀"