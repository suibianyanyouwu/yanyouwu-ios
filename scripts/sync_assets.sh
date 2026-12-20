#!/bin/bash
#
# sync_assets.sh — 从 Android 工程同步引擎资源（知识库 + 三档模型）到本工程的 EngineAssets/
#
# 用法：
#   bash scripts/sync_assets.sh [Android 工程 assets 目录]
#
# 默认源目录（与 Android 工程同级的约定位置）：
#   ../../2026-12-19-13-27-07/warframe-ai/android-apk/assets
#
# 同步内容：
#   EngineAssets/kb.sqlite            知识库（约 533 MB，47,341 词条 / 272,046 片段）
#   EngineAssets/model-2b.gguf        默认模型 Qwen3.5-2B（约 1.19 GB）
#   EngineAssets/model-1.7b.gguf      轻量模型 Qwen3-1.7B（约 1.03 GB）
#   EngineAssets/model-0.8b.gguf      省内存模型 Qwen3.5-0.8B（约 508 MB）
#   EngineAssets/version.txt          版本清单（用于校验大小；App 内 LibraryDrawer 与设置页会显示版本）
#   YanYouWu/Resources/Assets.xcassets/game-*.imageset/*.png   （若源目录有 games/ 且目标缺失）
#
# 说明：资源直接从 App 包内 mmap 读取，不会拷到沙盒；同步只是把文件放进工程目录。
#

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${1:-${YYW_ANDROID_ASSETS:-$ROOT/../../2026-12-19-13-27-07/warframe-ai/android-apk/assets}}"
DEST="$ROOT/EngineAssets"
XCASSETS="$ROOT/YanYouWu/Resources/Assets.xcassets"

say() { printf '\033[1;33m[sync_assets]\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m[sync_assets] 错误：\033[0m%s\n' "$*" >&2; exit 1; }

[ -d "$SRC" ] || die "找不到 Android 资源目录：$SRC（可把它作为第一个参数传入）"
mkdir -p "$DEST"

# 取文件字节数（macOS：stat -f %z；其它 Unix：stat -c %s）
fsize() {
  local n
  n=$(stat -f %z "$1" 2>/dev/null || true)
  case "$n" in
    ''|*[!0-9]*) n=$(stat -c %s "$1" 2>/dev/null || echo -1) ;;
  esac
  echo "$n"
}

# ── 1. 拷贝文件（大小一致则跳过；macOS 上用 APFS clonefile 加速） ─────────────
copy_file() {
  local src="$1" dst="$2"
  if [ -f "$dst" ]; then
    local ssize dsize
    ssize=$(fsize "$src")
    dsize=$(fsize "$dst")
    if [ "$ssize" = "$dsize" ]; then
      say "已是最新：$(basename "$dst")（$dsize 字节）"
      return 0
    fi
  fi
  rm -f "$dst"
  if ! cp -c "$src" "$dst" 2>/dev/null; then
    cp "$src" "$dst"
  fi
  say "已同步：$(basename "$dst")（$(fsize "$dst") 字节）"
}

copy_file "$SRC/kb.sqlite" "$DEST/kb.sqlite"
if [ -f "$SRC/version.txt" ]; then
  copy_file "$SRC/version.txt" "$DEST/version.txt"
fi

shopt -s nullglob
models=("$SRC"/model-*.gguf)
shopt -u nullglob
[ "${#models[@]}" -gt 0 ] || die "$SRC 下没有 model-*.gguf 模型文件"
for m in "${models[@]}"; do
  copy_file "$m" "$DEST/$(basename "$m")"
done

# ── 2. 按 version.txt 校验大小（格式：版本|kb大小|model-2b.gguf:大小|...） ────
if [ -f "$DEST/version.txt" ]; then
  IFS='|' read -r ver kb_size models_field < "$DEST/version.txt" || true
  say "版本清单：$ver"
  if [ -n "${kb_size:-}" ]; then
    actual=$(fsize "$DEST/kb.sqlite")
    if [ "$actual" = "$kb_size" ]; then
      say "校验通过：kb.sqlite = $kb_size 字节"
    else
      say "⚠️ 校验不一致：kb.sqlite 实际 $actual 字节，清单写的是 $kb_size 字节——请确认知识库版本。"
    fi
  fi
  if [ -n "${models_field:-}" ]; then
    IFS=';' read -r -a entries <<< "$(echo "$models_field" | tr '|' ';')" || true
    for e in "${entries[@]:-}"; do
      [ -n "$e" ] || continue
      name="${e%%:*}"; size="${e##*:}"
      if [ -f "$DEST/$name" ]; then
        actual=$(fsize "$DEST/$name")
        if [ "$actual" = "$size" ]; then
          say "校验通过：$name = $size 字节"
        else
          say "⚠️ 校验不一致：$name 实际 $actual 字节，清单写的是 $size 字节。"
        fi
      else
        say "⚠️ 清单里的 $name 不在 EngineAssets/ 中（App 内模型列表会按实际存在的文件展示）。"
      fi
    done
  fi
fi

# ── 3. 游戏图标（可选：目标缺图时才从 Android games/ 补） ────────────────────
if [ -d "$SRC/games" ]; then
  for key in warframe genshin hsr wuthering isaac lobotomy ruina limbus maoxuan; do
    img="$SRC/games/$key.png"
    set_dir="$XCASSETS/game-$key.imageset"
    [ -f "$img" ] || continue
    [ -d "$set_dir" ] || continue
    if [ ! -f "$set_dir/$key.png" ]; then
      cp "$img" "$set_dir/$key.png"
      say "已补充游戏图标：game-$key/$key.png"
    fi
  done
fi

say "完成 ✅  EngineAssets/："
ls -lh "$DEST"
