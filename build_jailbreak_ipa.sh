#!/bin/bash
# 在 macOS + Xcode + XcodeGen 上运行：编译无签名越狱版并打成 IPA。
# 用法：bash build_jailbreak_ipa.sh
set -euo pipefail
cd "$(dirname "$0")"
command -v xcodegen >/dev/null || { echo "先安装 XcodeGen：brew install xcodegen"; exit 1; }
command -v xcodebuild >/dev/null || { echo "需要 macOS 上的 Xcode"; exit 1; }
xcodegen generate
rm -rf build
mkdir -p build
xcodebuild -project HugoPlayerJB.xcodeproj -scheme HugoPlayerJB -configuration Release -sdk iphoneos -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO build
APP="build/DerivedData/Build/Products/Release-iphoneos/HugoPlayerJB.app"
[ -d "$APP" ] || { echo "没有找到编译产物 $APP"; exit 1; }
if command -v ldid >/dev/null; then ldid -S "$APP/HugoPlayerJB"; echo "已用 ldid 伪签名"; else echo "未安装 ldid，保持无签名；越狱机有 AppSync Unified 可装，否则先 brew install ldid 再重跑"; fi
rm -rf build/Payload build/HugoPlayerJB-jailbreak.ipa
mkdir -p build/Payload
cp -R "$APP" build/Payload/
(cd build && zip -qry HugoPlayerJB-jailbreak.ipa Payload)
echo "IPA: $(pwd)/build/HugoPlayerJB-jailbreak.ipa"
