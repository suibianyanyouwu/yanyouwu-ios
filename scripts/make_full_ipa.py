#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
make_full_ipa.py — 把云端编出的「未签名 IPA」和本地的 EngineAssets 合成完整 IPA（Windows / macOS / Linux 通用，只需 Python 3.8+）

背景：
  GitHub 云端构建产物 YanYouWu-unsigned.ipa 只有代码与界面（几十 MB），不含 3.3 GB 的知识库与三档模型
  （它们被 .gitignore 排除，不进仓库）。本脚本把 EngineAssets/ 里的
      kb.sqlite、model-2b.gguf、model-1.7b.gguf、model-0.8b.gguf、version.txt
  放进 App 包的 Engine/ 子目录（与 embed_assets.sh 在 Xcode 里的位置一致），重新打成可直接交给 Sideloadly
  签名安装的 IPA。

用法：
  python scripts/make_full_ipa.py YanYouWu-unsigned.ipa
  python scripts/make_full_ipa.py YanYouWu-unsigned.ipa -o YanYouWu-full.ipa --assets EngineAssets
  python scripts/make_full_ipa.py --check                     # 只检查 EngineAssets 是否齐全，不合成

说明：
  · 纯流式拷贝，不产生额外临时文件；输出约 3.4 GB，请预留 ≥ 4 GB 磁盘空间。
  · .gguf / .sqlite 以「存储」方式写入 zip（它们本身已是压缩/二进制数据，再压缩只浪费时间）。
  · 未签名 IPA 的 Engine/ 目录会被清空重建，重复执行本脚本结果一致。
  · 之后用 Sideloadly（Windows）拖入输出文件，填 Apple ID 即可签名安装；免费 Apple ID 7 天有效，可用 Sideloadly 自动续签。
"""

import argparse
import os
import shutil
import sys
import time
import zipfile

APP_NAME_FALLBACK = "YanYouWu.app"
ENGINE_DIR = "Engine"
STORE_EXTS = (".gguf", ".sqlite")


def human(n: int) -> str:
    f = float(n)
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if abs(f) < 1024.0 or unit == "TB":
            return f"{f:.1f} {unit}" if unit != "B" else f"{int(f)} B"
        f /= 1024.0
    return f"{f:.1f} TB"


def die(msg: str, code: int = 1) -> None:
    print(f"[make_full_ipa] 错误：{msg}", file=sys.stderr)
    sys.exit(code)


def info(msg: str) -> None:
    print(f"[make_full_ipa] {msg}", flush=True)


def collect_assets(assets_dir: str):
    """返回 [(文件名, 绝对路径, 字节数)]；kb.sqlite 与 version.txt 必需，模型按实际存在的收集。"""
    if not os.path.isdir(assets_dir):
        die(f"找不到引擎资源目录：{assets_dir}")
    kb = os.path.join(assets_dir, "kb.sqlite")
    if not os.path.isfile(kb):
        die(f"缺少 {kb}（请确认 EngineAssets 目录正确，或先运行 scripts/sync_assets.sh）")

    names = ["kb.sqlite", "version.txt"]
    models = sorted(f for f in os.listdir(assets_dir) if f.startswith("model-") and f.endswith(".gguf"))
    if not models:
        die(f"{assets_dir} 下没有 model-*.gguf 模型文件")
    names.extend(models)

    out = []
    for n in names:
        p = os.path.join(assets_dir, n)
        if not os.path.isfile(p):
            if n == "version.txt":
                info("提示：没有 version.txt，App 内版本信息会显示为「未知」，不影响使用")
                continue
            die(f"缺少 {p}")
        out.append((n, p, os.path.getsize(p)))
    return out


def check_sizes(assets_dir: str, assets) -> None:
    """按 version.txt 核对大小（格式：版本|kb大小|model-2b.gguf:大小|...）。"""
    vt = os.path.join(assets_dir, "version.txt")
    if not os.path.isfile(vt):
        return
    try:
        parts = open(vt, "r", encoding="utf-8").read().strip().split("|")
    except OSError:
        return
    if len(parts) < 2:
        return
    info(f"版本清单：{parts[0]}")
    expect = {}
    if parts[1].isdigit():
        expect["kb.sqlite"] = int(parts[1])
    for item in parts[2:]:
        if ":" in item:
            k, v = item.rsplit(":", 1)
            if v.isdigit():
                expect[k] = int(v)
    sized = {n: s for n, _, s in assets}
    for n, s in sized.items():
        e = expect.get(n)
        if e is None:
            continue
        if e == s:
            info(f"  校验通过：{n} = {s:,} 字节")
        else:
            info(f"  ⚠️ 校验不一致：{n} 实际 {s:,} 字节，清单写的是 {e:,} 字节（请确认资源版本一致）")
    for n in expect:
        if n not in sized:
            info(f"  ⚠️ 清单里的 {n} 不在 EngineAssets/ 中")


def detect_app_dir(zf: zipfile.ZipFile) -> str:
    """在未签名 IPA 的条目里找 Payload/xxx.app/ 目录前缀（以 / 结尾）。"""
    for name in zf.namelist():
        parts = name.split("/")
        if len(parts) >= 2 and parts[0] == "Payload" and parts[1].endswith(".app") and name.endswith("/"):
            return f"Payload/{parts[1]}/"
    # 有的 zip 工具不写目录条目，退化为按文件条目推断
    for name in zf.namelist():
        parts = name.split("/")
        if len(parts) >= 2 and parts[0] == "Payload" and parts[1].endswith(".app"):
            return f"Payload/{parts[1]}/"
    die("输入文件不是有效的 IPA：其中没有 Payload/*.app/（请确认下载的是 YanYouWu-unsigned.ipa）")
    return ""


def build_full_ipa(src_ipa: str, assets_dir: str, out_ipa: str, assets) -> None:
    if os.path.abspath(src_ipa) == os.path.abspath(out_ipa):
        die("输出文件不能覆盖输入文件，请用 -o 指定另一个文件名")

    need = sum(s for _, _, s in assets)
    free = shutil.disk_usage(os.path.dirname(os.path.abspath(out_ipa)) or ".").free
    if free < need + 256 * 1024 * 1024:
        die(f"磁盘空间不足：输出约需 {human(need)}，当前可用 {human(free)}")

    try:
        zin = zipfile.ZipFile(src_ipa, "r")
    except zipfile.BadZipFile:
        die(f"无法打开 {src_ipa}：不是有效的 zip / IPA 文件")

    with zin:
        app_prefix = detect_app_dir(zin)
        engine_prefix = app_prefix + ENGINE_DIR + "/"
        info(f"App 包目录：{app_prefix}")

        # 快速确认是未签名的开发构建（仅提示，不阻断）
        names = zin.namelist()
        if not any(n == app_prefix + "Info.plist" for n in names):
            info("提示：App 包里没有 Info.plist？继续尝试合成，但该 IPA 可能不完整")
        if not any(n.startswith(app_prefix + "Frameworks/") for n in names):
            info("提示：App 包里没有 Frameworks/（本工程为静态链接，属正常）")

        tmp_out = out_ipa + ".part"
        if os.path.exists(tmp_out):
            os.remove(tmp_out)

        t0 = time.time()
        total_in = 0
        total_out = 0
        with zipfile.ZipFile(tmp_out, "w", allowZip64=True) as zout:
            # 1) 原样搬运 App 代码与资源（跳过旧的 Engine/ 内容）
            skipped_engine = 0
            for item in zin.infolist():
                n = item.filename
                if n.startswith(engine_prefix) or n == engine_prefix.rstrip("/"):
                    skipped_engine += 1
                    continue
                zi = zipfile.ZipInfo(n, date_time=item.date_time)
                zi.external_attr = item.external_attr
                zi.internal_attr = item.internal_attr
                zi.create_system = item.create_system
                zi.compress_type = zipfile.ZIP_STORED if n.endswith("/") else zipfile.ZIP_DEFLATED
                zi.flag_bits |= 0x800  # UTF-8 文件名
                if n.endswith("/"):
                    zout.writestr(zi, b"")
                else:
                    with zin.open(item, "r") as fsrc, zout.open(zi, "w") as fdst:
                        shutil.copyfileobj(fsrc, fdst, 1024 * 1024)
                    total_in += item.file_size
            if skipped_engine:
                info(f"已移除未签名 IPA 里旧的 Engine/ 内容（{skipped_engine} 项），改为注入本地资源")

            # 2) 写入 Engine/ 资源（kb.sqlite、version.txt、model-*.gguf）
            for n, path, size in assets:
                arc = engine_prefix + n
                zi = zipfile.ZipInfo(arc, date_time=(2026, 1, 1, 0, 0, 0))
                zi.compress_type = zipfile.ZIP_STORED
                zi.external_attr = (0o100644 & 0xFFFF) << 16
                zi.flag_bits |= 0x800
                t1 = time.time()
                with open(path, "rb") as fsrc, zout.open(zi, "w") as fdst:
                    shutil.copyfileobj(fsrc, fdst, 4 * 1024 * 1024)
                total_out += size
                info(f"  注入 {arc}  ({human(size)}，{time.time() - t1:.1f}s)")

            zout.comment = b"YanYouWu full IPA (unsigned) - inject EngineAssets via scripts/make_full_ipa.py"

        os.replace(tmp_out, out_ipa)

    info("完成 ✅")
    info(f"  输出：{out_ipa}（{human(os.path.getsize(out_ipa))}，耗时 {time.time() - t0:.1f}s）")
    info(f"  其中原 App 内容 {human(total_in)} + 注入的引擎资源 {human(total_out)}")
    info("下一步：Windows 上打开 Sideloadly，把这个 IPA 拖进去，填 Apple ID → Start；")
    info("        iPhone 首次安装后到 设置 → 通用 → VPN 与设备管理 里信任你的开发者证书，并在 设置 → 隐私与安全性 → 开发者模式 中开启开发者模式。")


def main() -> None:
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.dirname(here)

    ap = argparse.ArgumentParser(
        description="把未签名 IPA 与 EngineAssets 合成完整的「言有物」IPA（供 Sideloadly 签名安装）",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=__doc__,
    )
    ap.add_argument("ipa", nargs="?", help="GitHub Actions 下载的未签名 IPA，例如 YanYouWu-unsigned.ipa")
    ap.add_argument("-o", "--output", default=None, help="输出文件名（默认：<输入名>-full.ipa）")
    ap.add_argument("--assets", default=os.path.join(root, "EngineAssets"), help="引擎资源目录（默认：工程内 EngineAssets/）")
    ap.add_argument("--check", action="store_true", help="只检查 EngineAssets 是否齐全并打印大小，不合成 IPA")
    args = ap.parse_args()

    assets_dir = os.path.abspath(args.assets)
    assets = collect_assets(assets_dir)
    total = sum(s for _, _, s in assets)
    info(f"引擎资源：{assets_dir}")
    for n, _, s in assets:
        info(f"  {n:20s} {human(s):>10s}")
    info(f"  合计 {human(total)}")
    check_sizes(assets_dir, assets)

    if args.check:
        info("--check 完成：资源齐全，可以合成 IPA")
        return

    if not args.ipa:
        ap.print_help()
        die("请提供未签名 IPA 路径（或使用 --check 只检查资源）")
    if not os.path.isfile(args.ipa):
        die(f"找不到输入文件：{args.ipa}")

    if args.output:
        out_ipa = os.path.abspath(args.output)
    else:
        base, ext = os.path.splitext(os.path.abspath(args.ipa))
        out_ipa = base + "-full" + (ext or ".ipa")

    build_full_ipa(os.path.abspath(args.ipa), assets_dir, out_ipa, assets)


if __name__ == "__main__":
    main()
