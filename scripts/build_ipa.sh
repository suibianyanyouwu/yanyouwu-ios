#!/bin/bash
#
# build_ipa.sh — 命令行归档并导出 .ipa（可选；也可以直接用 Xcode 的 Product > Archive）
#
# 用法：
#   DEVELOPMENT_TEAM=XXXXXXXXXX bash scripts/build_ipa.sh
#
# 可选环境变量：
#   DEVELOPMENT_TEAM    Apple 开发者团队 ID（10 位，Xcode > Settings > Accounts 中查看；必填）
#   EXPORT_METHOD       导出方式，默认 debugging（真机调试安装）；上架/Ad Hoc 可传 release-testing
#   BUILD_NUMBER        构建号（默认取当前时间戳，写入 CFBundleVersion）
#   SKIP_ENGINE_CHECK=1 跳过 llama.cpp 集成检查（不推荐）
#
# 产物：
#   build/YanYouWu.xcarchive
#   build/ipa/YanYouWu.ipa
#
# 注意：App 内置知识库 + 三档模型，安装包约 3.4 GB，归档与导出会比较耗时、需要充足磁盘空间。
#       如果只是想在自己手机上用，最快的方式是 Xcode 打开工程 → 选择真机 → Run（免费 Apple ID 也可，7 天有效）。
#

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCHEME="YanYouWu"
PROJECT="$ROOT/YanYouWu.xcodeproj"
ARCHIVE="$ROOT/build/YanYouWu.xcarchive"
EXPORT_DIR="$ROOT/build/ipa"
EXPORT_METHOD="${EXPORT_METHOD:-debugging}"

say() { printf '\033[1;33m[build_ipa]\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m[build_ipa] 错误：\033[0m%s\n' "$*" >&2; exit 1; }

[ "$(uname -s)" = "Darwin" ] || die "需要在 macOS 上运行。"
[ -n "${DEVELOPMENT_TEAM:-}" ] || die "请指定开发团队：DEVELOPMENT_TEAM=XXXXXXXXXX bash scripts/build_ipa.sh"

if [ "${SKIP_ENGINE_CHECK:-0}" != "1" ] && [ ! -d "$ROOT/Frameworks/LLama.xcframework" ]; then
  die "未找到 Frameworks/LLama.xcframework。请先运行：bash scripts/setup_engine.sh"
fi
[ -f "$ROOT/EngineAssets/kb.sqlite" ] || die "未找到 EngineAssets/kb.sqlite。请先运行：bash scripts/sync_assets.sh"

BUILD_NUMBER="${BUILD_NUMBER:-$(date +%Y%m%d%H%M)}"
mkdir -p "$ROOT/build"

say "归档（Release，generic iOS device）…"
xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  archive

say "导出 IPA（method=$EXPORT_METHOD）…"
rm -rf "$EXPORT_DIR"
mkdir -p "$EXPORT_DIR"

cat > "$ROOT/build/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>${EXPORT_METHOD}</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>teamID</key>
	<string>${DEVELOPMENT_TEAM}</string>
	<key>compileBitcode</key>
	<false/>
	<key>stripSwiftSymbols</key>
	<true/>
	<key>destination</key>
	<string>export</string>
</dict>
</plist>
PLIST

xcodebuild \
  -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$ROOT/build/ExportOptions.plist" \
  -exportPath "$EXPORT_DIR" \
  -allowProvisioningUpdates

say "完成 ✅"
ls -lh "$EXPORT_DIR"
say "IPA 位于 $EXPORT_DIR/*.ipa（安装：Apple Configurator / Xcode > Devices and Simulators 拖入）。"
