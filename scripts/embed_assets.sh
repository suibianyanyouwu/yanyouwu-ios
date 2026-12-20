#!/bin/bash
#
# embed_assets.sh — Xcode 构建阶段脚本（Embed Engine Assets）
#
# 把工程根目录 EngineAssets/ 里的知识库与三档 GGUF 模型拷进 App 包的 Engine/ 子目录：
#     YanYouWu.app/Engine/kb.sqlite
#     YanYouWu.app/Engine/model-2b.gguf / model-1.7b.gguf / model-0.8b.gguf
#     YanYouWu.app/Engine/version.txt
#
# 设计要点：
#   · 资源留在 App 包里由引擎直接 mmap（SQLite 只读打开 + llama.cpp LLAMA_LOAD_MODE_MMAP），
#     首次启动不需要解压 / 拷贝到沙盒，也不占额外磁盘；
#   · macOS 上优先用 `cp -c`（APFS clonefile，写时复制）——几 GB 的文件拷贝几乎瞬时且不额外占空间；
#   · 已存在且大小一致的目标文件跳过，重复构建很快；
#   · 环境变量：
#       YYW_ALLOW_MISSING_ASSETS=1  资源缺失时不报错（只用于只调界面的模拟器预览）
#       YYW_ENGINE_ASSETS=<dir>     自定义引擎资源目录（默认 $SRCROOT/EngineAssets）
#

set -euo pipefail

SRC_ROOT="${SRCROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
ASSETS_DIR="${YYW_ENGINE_ASSETS:-$SRC_ROOT/EngineAssets}"

if [ -z "${TARGET_BUILD_DIR:-}" ] || [ -z "${UNLOCALIZED_RESOURCES_FOLDER_PATH:-}" ]; then
  echo "note: embed_assets.sh 需要在 Xcode 构建阶段运行（缺少 TARGET_BUILD_DIR），已跳过。" >&2
  exit 0
fi

DEST_DIR="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/Engine"
mkdir -p "$DEST_DIR"

# ── 1. 知识库检查 ────────────────────────────────────────────────────────────
if [ ! -f "$ASSETS_DIR/kb.sqlite" ]; then
  if [ "${YYW_ALLOW_MISSING_ASSETS:-0}" = "1" ]; then
    echo "warning: 未找到 $ASSETS_DIR/kb.sqlite（YYW_ALLOW_MISSING_ASSETS=1，跳过引擎资源嵌入）。App 启动后会提示知识库缺失。" >&2
    exit 0
  fi
  echo "error: 未找到 $ASSETS_DIR/kb.sqlite" >&2
  echo "       请先运行 scripts/sync_assets.sh 从 Android 工程复制引擎资源；" >&2
  echo "       或设置 YYW_ALLOW_MISSING_ASSETS=1 只构建界面。" >&2
  exit 1
fi

# ── 2. 需要嵌入的文件清单 ────────────────────────────────────────────────────
FILES=(kb.sqlite version.txt)
shopt -s nullglob
for m in "$ASSETS_DIR"/model-*.gguf; do
  FILES+=("$(basename "$m")")
done
shopt -u nullglob

# ── 3. 增量拷贝 ──────────────────────────────────────────────────────────────
# 取文件字节数（macOS：stat -f %z；其它 Unix：stat -c %s）
fsize() {
  local n
  n=$(stat -f %z "$1" 2>/dev/null || true)
  case "$n" in
    ''|*[!0-9]*) n=$(stat -c %s "$1" 2>/dev/null || echo -1) ;;
  esac
  echo "$n"
}

copy_one() {
  local src="$1" dst="$2"
  if [ -f "$dst" ]; then
    local ssize dsize
    ssize=$(fsize "$src")
    dsize=$(fsize "$dst")
    if [ "$ssize" = "$dsize" ]; then
      # 大小一致：源文件不比目标新则直接跳过；否则逐字节比较（避免同大小改动漏拷）
      if [ "$src" -ot "$dst" ]; then
        return 0
      fi
      if cmp -s "$src" "$dst"; then
        touch "$dst" 2>/dev/null || true
        return 0
      fi
    fi
  fi
  rm -f "$dst"
  # APFS clonefile 优先（Xcode 的 DerivedData 一般在同一 APFS 卷上）；失败则退回普通拷贝
  if ! cp -c "$src" "$dst" 2>/dev/null; then
    cp "$src" "$dst"
  fi
  return 1
}

copied=0
for f in "${FILES[@]}"; do
  src="$ASSETS_DIR/$f"
  if [ ! -f "$src" ]; then
    echo "warning: 缺少引擎资源 $src（已跳过）" >&2
    continue
  fi
  if ! copy_one "$src" "$DEST_DIR/$f"; then
    copied=$((copied + 1))
  fi
done

# ── 4. 清理不再存在的旧模型（例如改过模型清单） ─────────────────────────────
for old in "$DEST_DIR"/model-*.gguf; do
  [ -e "$old" ] || continue
  if [ ! -f "$ASSETS_DIR/$(basename "$old")" ]; then
    rm -f "$old"
  fi
done

# ── 5. 构建日志提示 ──────────────────────────────────────────────────────────
if [ -d "$SRC_ROOT/Frameworks/LLama.xcframework" ]; then
  engine_note="已集成 llama.cpp"
else
  engine_note="⚠️ 未找到 Frameworks/LLama.xcframework：当前为占位引擎，可浏览图书馆但不能推理。请阅读 README_IOS.md 运行 scripts/setup_engine.sh"
fi

if [ "$copied" -gt 0 ]; then
  echo "note: Embed Engine Assets — 更新了 $copied 个文件 → $DEST_DIR"
else
  echo "note: Embed Engine Assets — 引擎资源已是最新（$DEST_DIR）"
fi
echo "note: $engine_note"
