#!/bin/bash
#
# Linux 交叉编译脚本：用 clang + ld64.lld + 导出的 iPhoneOS SDK 产出与 macOS 版
# 一致的 arm64 + arm64e 通用 dylib（iOS 15 版 / iOS 14 版各一个）。
#
# 依赖：
#   sudo apt-get install -y clang lld   # 需要 ld64.lld（Mach-O 链接器）
#   theos/sdks 里的 iPhoneOS16.5.sdk（默认从 $SDK_ROOT 读取）
#
# 用法：
#   IOS_SDK=/path/iPhoneOS16.5.sdk ./tools/linux/build-linux.sh
#
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$REPO_ROOT"

IOS_SDK="${IOS_SDK:-$HOME/work/sdks/iPhoneOS16.5.sdk}"
VERSION="$(grep -m1 '^VERSION :=' Makefile | awk '{print $3}')"
SOURCES=(PortEntry.m antforest/AntForestManager.m antforest/StepSimulator.m antforest/DebugTool/Tool.m antforest/DebugTool/UIView+Toast.m)
COMPAT_SRC="tools/linux/darwin_runtime_compat.c"
INCLUDES=(-Iantforest -Iantforest/Headers/PSDJsBridge -Iantforest/Headers/PSDJsBridge/Protocol -Iantforest/DebugTool)
FRAMEWORKS=(-framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics -framework WebKit)

LIPO_BIN="$(command -v llvm-lipo-14 || command -v llvm-lipo || command -v lipo || true)"
CLANG_BIN="${CLANG:-clang}"

if [ ! -d "$IOS_SDK" ]; then
    echo "找不到 iOS SDK：$IOS_SDK（可用 IOS_SDK=/path/to/iPhoneOS16.5.sdk 指定）" >&2
    exit 1
fi
if [ -z "$LIPO_BIN" ]; then
    echo "找不到 llvm-lipo，无法合成通用二进制（sudo apt-get install -y llvm）" >&2
    exit 1
fi

mkdir -p build
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

build_slice() { # $1=arch $2=min_ios $3=output
    echo "→ 编译 $1 / iOS $2"
    "$CLANG_BIN" -target "$1-apple-ios$2.0" -isysroot "$IOS_SDK" -fobjc-arc -dynamiclib \
        "${SOURCES[@]}" "$COMPAT_SRC" "${INCLUDES[@]}" "${FRAMEWORKS[@]}" \
        -fuse-ld=lld -Wl,-adhoc_codesign -o "$3"
}

slice_subtype() { # 输出切片 cpu 子类型
    llvm-objdump --macho --private-headers "$1" 2>/dev/null | awk '/magic cputype/ {getline; print $3}' | head -1
}

build_universal() { # $1=min_ios $2=final_output
    local min_ios="$1" out="$2"
    build_slice arm64 "$min_ios" "$TMP_DIR/arm64-$min_ios.dylib"
    build_slice arm64e "$min_ios" "$TMP_DIR/arm64e-$min_ios.dylib"
    if [ "$(slice_subtype "$TMP_DIR/arm64e-$min_ios.dylib")" = "ARM64E" ]; then
        "$LIPO_BIN" -create "$TMP_DIR/arm64-$min_ios.dylib" "$TMP_DIR/arm64e-$min_ios.dylib" -output "$out"
    else
        # Ubuntu 版 clang/ld64.lld 不会生成真正的 arm64e 切片（无指针认证、子类型仍是 ARM64），
        # 硬合成通用二进制会让 lipo 报“同一架构”并把错误切片带进产物，这里直接输出 arm64。
        cp "$TMP_DIR/arm64-$min_ios.dylib" "$out"
        echo "   ! 当前工具链未产出 arm64e 切片，已输出 arm64 单架构（App Store 版支付宝为 arm64，可正常注入）"
    fi
    echo "   ✓ $out"
}

build_universal 15 "build/AntForestPort-$VERSION.dylib"
build_universal 14 "build/AntForestPort-$VERSION-iOS14.dylib"

echo "完成："
"$LIPO_BIN" -info "build/AntForestPort-$VERSION.dylib" 2>/dev/null || true
"$LIPO_BIN" -info "build/AntForestPort-$VERSION-iOS14.dylib" 2>/dev/null || true
