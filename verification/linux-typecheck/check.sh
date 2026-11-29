#!/usr/bin/env bash
# 在 Linux 上对 iOS 应用层做静态类型检查（不产生可运行产物）。
# 用法：./verification/linux-typecheck/check.sh
set -euo pipefail
cd "$(dirname "$0")/../.."

SWIFT=${SWIFT:-swift}
MODS=${MODS:-/tmp/woad-typecheck-mods}
mkdir -p "$MODS"

echo "== 编译桩模块 UIKit/Combine/SwiftUI"
"$SWIFT"c -emit-module -module-name UIKit -emit-module-path "$MODS/UIKit.swiftmodule" verification/linux-typecheck/stubs/UIKit.swift
"$SWIFT"c -emit-module -module-name Combine -emit-module-path "$MODS/Combine.swiftmodule" verification/linux-typecheck/stubs/Combine.swift
"$SWIFT"c -emit-module -module-name SwiftUI -emit-module-path "$MODS/SwiftUI.swiftmodule" -I "$MODS" verification/linux-typecheck/stubs/SwiftUI.swift

echo "== 类型检查全部工程源码（Core + Data + UI + App）"
FILES=$(find WorkshopOnIOS -name "*.swift" | grep -v "UI/Glass.swift" | sort)
FILES="$FILES verification/linux-typecheck/stubs/GlassStub.swift"
# 先构建 WorkshopCore 以取得 CShims 模块
"$SWIFT" build --product verify > /dev/null 2>&1 || true
"$SWIFT"c -typecheck -I "$MODS" -I .build/debug -module-name WorkshopOnIOS $FILES
echo "== 通过：0 errors"
