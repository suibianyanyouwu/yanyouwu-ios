#!/bin/bash
#
# setup_engine.sh — 在 macOS 上编译 llama.cpp（iOS 静态库）并集成为 Frameworks/LLama.xcframework
#
# 用法：
#   bash scripts/setup_engine.sh
#
# 前置条件：
#   · macOS + 已安装 Xcode 26（含 iOS SDK 与命令行工具：xcode-select --install）
#   · cmake（brew install cmake）
#
# 产物：
#   Frameworks/include/*.h            llama.h / ggml.h 等头文件（供 LlamaBridge.cpp #include "llama.h"）
#   Frameworks/LLama.xcframework      iPhone 真机(iphoneos/arm64) + 模拟器(iphonesimulator/arm64) 两片静态库
#   .build/                           源码与中间产物（已在 .gitignore 中忽略）
#
# 版本对齐：
#   默认检出 llama.cpp 提交 f5e6915c（2026-11-23），与 Android 版「言有物」所用的
#   llama-cpp-python 0.3.38 vendor 源码一致——同一套 llama_* API（llama_model_load_from_file /
#   LLAMA_LOAD_MODE_MMAP / llama_memory_clear / llama_tokenize(vocab, ...) / llama_batch_get_one 等），
#   保证同一份 GGUF 模型在 iOS 与 Android 上行为一致。
#   可用环境变量覆盖：
#     LLAMA_COMMIT=<sha>     指定 llama.cpp 提交
#     LLAMA_DIR=<dir>        使用本机已有的 llama.cpp 源码目录（不克隆）
#     YYW_DEPS_DIR=<dir>     中间构建目录（默认 .build/llama-build）
#     YYW_DEPLOYMENT_TARGET  最低 iOS 版本（默认 26.0，与工程设置一致）
#
# 说明：本脚本以纯 CPU 方式编译（GGML_METAL=OFF）。与 Android 端一样 n_gpu_layers = 0，
#       不依赖 Metal 着色器编译与 GPU 显存；如以后想启用 Metal 加速，可改为 -DGGML_METAL=ON
#       并把 LlamaBridge.cpp 里的 mp.n_gpu_layers 调大（需同时把 llama.cpp 的 metal 资源打进包里）。
#

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LLAMA_COMMIT="${LLAMA_COMMIT:-f5e6915c28f10330885fcb9243a93ae98d3115ab}"
LLAMA_DIR="${LLAMA_DIR:-$ROOT/.build/llama.cpp}"
DEPS_DIR="${YYW_DEPS_DIR:-$ROOT/.build/llama-build}"
DEPLOY="${YYW_DEPLOYMENT_TARGET:-26.0}"
OUT_DIR="$ROOT/Frameworks"
WORKERS="$(sysctl -n hw.ncpu 2>/dev/null || echo 4)"

say() { printf '\033[1;33m[setup_engine]\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m[setup_engine] 错误：\033[0m%s\n' "$*" >&2; exit 1; }

# ── 0. 环境检查 ──────────────────────────────────────────────────────────────
[ "$(uname -s)" = "Darwin" ] || die "需要在 macOS 上运行（需要 Xcode 与 iOS SDK）。"
xcode-select -p >/dev/null 2>&1 || die "未找到 Xcode 命令行工具，请先安装 Xcode 26 并运行：sudo xcode-select -s /Applications/Xcode.app"
command -v xcrun >/dev/null 2>&1 || die "未找到 xcrun。"
xcrun --sdk iphoneos --show-sdk-path >/dev/null 2>&1 || die "未找到 iOS SDK（iphoneos）。请安装 Xcode 26。"
command -v cmake >/dev/null 2>&1 || die "未找到 cmake。请先运行：brew install cmake"
command -v git >/dev/null 2>&1 || die "未找到 git。"

say "Xcode: $(xcodebuild -version | head -1)，cmake: $(cmake --version | head -1)"

# ── 1. 准备 llama.cpp 源码 ────────────────────────────────────────────────────
if [ ! -d "$LLAMA_DIR/include" ]; then
  say "克隆 llama.cpp → $LLAMA_DIR"
  mkdir -p "$(dirname "$LLAMA_DIR")"
  git clone https://github.com/ggml-org/llama.cpp.git "$LLAMA_DIR"
fi

if git -C "$LLAMA_DIR" rev-parse --git-dir >/dev/null 2>&1; then
  if ! git -C "$LLAMA_DIR" cat-file -e "${LLAMA_COMMIT}^{commit}" 2>/dev/null; then
    say "获取提交 $LLAMA_COMMIT"
    git -C "$LLAMA_DIR" fetch origin "$LLAMA_COMMIT" --depth 1 2>/dev/null \
      || git -C "$LLAMA_DIR" fetch origin 2>/dev/null \
      || true
  fi
  if git -C "$LLAMA_DIR" cat-file -e "${LLAMA_COMMIT}^{commit}" 2>/dev/null; then
    git -C "$LLAMA_DIR" checkout --quiet --detach "$LLAMA_COMMIT"
    say "使用 llama.cpp 提交 ${LLAMA_COMMIT:0:10}（与 Android 版对齐）"
  else
    say "⚠️ 无法获取提交 $LLAMA_COMMIT，改用现有 HEAD（API 可能不同，如编译/链接失败请检查 LlamaBridge.cpp）"
  fi
fi

# ── 2. 交叉编译两片静态库 ─────────────────────────────────────────────────────
build_slice() {
  local name="$1" sysroot="$2"
  local bdir="$DEPS_DIR/$name"
  say "编译 llama.cpp → $name (sysroot=$sysroot, arm64)"

  cmake -S "$LLAMA_DIR" -B "$bdir" \
    -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_OSX_SYSROOT="$sysroot" \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="$DEPLOY" \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_BUILD_TYPE=Release \
    -DBUILD_SHARED_LIBS=OFF \
    -DLLAMA_BUILD_COMMON=OFF \
    -DLLAMA_BUILD_TESTS=OFF \
    -DLLAMA_BUILD_EXAMPLES=OFF \
    -DLLAMA_BUILD_TOOLS=OFF \
    -DLLAMA_BUILD_SERVER=OFF \
    -DGGML_METAL=OFF \
    -DGGML_OPENMP=OFF \
    -DGGML_NATIVE=OFF \
    -DGGML_BLAS=OFF \
    -DGGML_ACCELERATE=OFF \
    -DGGML_CCACHE=OFF \
    -DCMAKE_XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED=NO >/dev/null

  # 只构建 llama 目标（会带着 ggml / ggml-base / ggml-cpu 一起编译）
  cmake --build "$bdir" --target llama --config Release -j "$WORKERS"

  [ -f "$bdir/src/libllama.a" ] || die "编译完成但未找到 $bdir/src/libllama.a"
}

merge_slice() {
  local bdir="$1" out="$2"
  local libs=()
  for rel in \
    src/libllama.a \
    ggml/src/libggml.a \
    ggml/src/libggml-base.a \
    ggml/src/libggml-cpu.a \
    ggml/src/libggml-blas.a \
    ggml/src/libggml-metal.a; do
    [ -f "$bdir/$rel" ] && libs+=("$bdir/$rel")
  done
  # 兜底：如果 llama.cpp 把 ggml 子库放到了别的目录（不同版本目录结构略有差异），直接搜索 ggml 目录
  if [ "${#libs[@]}" -lt 2 ]; then
    while IFS= read -r f; do
      libs+=("$f")
    done < <(find "$bdir/ggml" -name 'libggml*.a' -not -path '*/CMakeFiles/*' 2>/dev/null | sort)
  fi
  [ "${#libs[@]}" -ge 1 ] || die "在 $bdir 下没有找到可合并的静态库"
  mkdir -p "$(dirname "$out")"
  rm -f "$out"
  # 合并成一个胖静态库，App 只需链接一个文件，避免漏链 ggml 子库
  xcrun libtool -static -no_warning_for_no_symbols -o "$out" "${libs[@]}"
  say "合并静态库 → $(basename "$out")（$(du -h "$out" | cut -f1)，$(xcrun lipo -archs "$out" 2>/dev/null || echo arm64)）"
}

mkdir -p "$DEPS_DIR/out" "$OUT_DIR"

build_slice "device" "iphoneos"
merge_slice "$DEPS_DIR/device" "$DEPS_DIR/out/libllama-device.a"

build_slice "simulator" "iphonesimulator"
merge_slice "$DEPS_DIR/simulator" "$DEPS_DIR/out/libllama-simulator.a"

# ── 3. 头文件 ────────────────────────────────────────────────────────────────
say "导出头文件 → Frameworks/include"
rm -rf "$OUT_DIR/include"
mkdir -p "$OUT_DIR/include"
cp "$LLAMA_DIR/include/"*.h "$OUT_DIR/include/"
cp "$LLAMA_DIR/ggml/include/"*.h "$OUT_DIR/include/"

# 留一份版本标记，方便以后核对
{
  echo "llama.cpp commit: $(git -C "$LLAMA_DIR" rev-parse HEAD 2>/dev/null || echo unknown)"
  echo "built: $(date '+%Y-%m-%d %H:%M:%S')"
  echo "deployment target: iOS $DEPLOY"
  echo "archs: arm64 (iphoneos + iphonesimulator)"
} > "$OUT_DIR/include/LLAMA_BUILD_INFO.txt"

# ── 4. 打成 XCFramework ──────────────────────────────────────────────────────
say "生成 Frameworks/LLama.xcframework"
rm -rf "$OUT_DIR/LLama.xcframework"
xcodebuild -create-xcframework \
  -library "$DEPS_DIR/out/libllama-device.a" \
  -library "$DEPS_DIR/out/libllama-simulator.a" \
  -headers "$OUT_DIR/include" \
  -output "$OUT_DIR/LLama.xcframework" >/dev/null

say "完成 ✅"
say "  $OUT_DIR/LLama.xcframework"
say "  $OUT_DIR/include/llama.h"
say "接下来：用 Xcode 打开 YanYouWu.xcodeproj，选择开发团队后运行到 iPhone 真机。"
