#!/bin/bash
# 一条命令出 .app。不依赖 Xcode：CLT 的 swiftc 直接编译
# （SwiftUI 在这台机器上编译不了 —— 没有 Xcode 就缺 SwiftUIMacros 插件，本版已改纯 AppKit）
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="PowerPulse"

# 签名身份：默认 ad-hoc；要分发就传 Developer ID
#   IDENTITY="Developer ID Application: Your Name (TEAMID)" \
#   APP_GROUP="TEAMID.com.autumnpants.powerpulse" \
#   APP_PROFILE="/path/to/app.provisionprofile" \
#   WIDGET_PROFILE="/path/to/widget.provisionprofile" \
#   NOTARY_PROFILE="powerpulse" ./build_app.sh
IDENTITY="${IDENTITY:--}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"
APP_PROFILE="${APP_PROFILE:-}"
WIDGET_PROFILE="${WIDGET_PROFILE:-}"
APP_GROUP="${APP_GROUP:-}"
ZIP_OUT="${ZIP_OUT:-}"
if [ -n "$APP_PROFILE" ] || [ -n "$WIDGET_PROFILE" ]; then
  if [ -z "$APP_GROUP" ]; then
    echo "❌ 指定 APP_PROFILE / WIDGET_PROFILE 时必须显式传入与描述文件一致的 APP_GROUP（格式：TEAMID.com.autumnpants.powerpulse）" >&2
    exit 1
  fi
fi
APP_HAS_GROUP=0
WIDGET_HAS_GROUP=0
if [ -n "$APP_GROUP" ] && [ -n "$APP_PROFILE" ] && [ -n "$WIDGET_PROFILE" ]; then
  APP_HAS_GROUP=1
  WIDGET_HAS_GROUP=1
fi
APP_DIR="$PROJECT_DIR/$APP_NAME.app"
VERSION="${VERSION:-3.0.0}"
BUILD_NUM="${BUILD_NUM:-300}"

STAGE_DIR="$(mktemp -d /tmp/pp_build.XXXXXX)"
APP_TMP_DEST=""
cleanup() {
  local rc=$?
  rm -rf "$STAGE_DIR" "${APP_TMP_DEST:-}"
  exit "$rc"
}
trap cleanup EXIT
STAGE_APP="$STAGE_DIR/$APP_NAME.app"

cd "$PROJECT_DIR"

echo "🔨 编译主程序 ${APP_NAME} ${VERSION} ..."
mkdir -p build
xcrun --sdk macosx swiftc -swift-version 5 -O -whole-module-optimization \
  -target arm64-apple-macos14.0 \
  -framework AppKit -framework IOKit \
  -framework UserNotifications -framework ServiceManagement -framework WidgetKit \
  -lsqlite3 \
  -o "build/$APP_NAME" \
  Sources/*.swift SourcesWidget/WidgetSnapshot.swift

echo "📦 打包 .app（暂存 ${STAGE_APP}）..."
rm -rf "$STAGE_APP"
mkdir -p "$STAGE_APP/Contents/MacOS" "$STAGE_APP/Contents/Resources"
cp "build/$APP_NAME" "$STAGE_APP/Contents/MacOS/$APP_NAME"

cat > "$STAGE_APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>PowerPulse</string>
    <key>CFBundleDisplayName</key><string>PowerPulse</string>
    <key>CFBundleIdentifier</key><string>com.autumnpants.powerpulse</string>
    <key>CFBundleVersion</key><string>${BUILD_NUM}</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleExecutable</key><string>PowerPulse</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>zh-Hans</string>
        <string>zh-Hant</string>
    </array>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHumanReadableCopyright</key><string>MIT © AutumnPants</string>
$( [ "$APP_HAS_GROUP" = "1" ] && printf '    <key>PowerPulseAppGroup</key><string>%s</string>\n' "$APP_GROUP" )
</dict>
</plist>
EOF

if [ -f assets/AppIcon.icns ]; then
  cp assets/AppIcon.icns "$STAGE_APP/Contents/Resources/AppIcon.icns"
fi
echo -n "APPL????" > "$STAGE_APP/Contents/PkgInfo"

# 仅在提供 APP_PROFILE 时嵌入描述文件并附加受限的 application-groups entitlement
APP_SIGN_ARGS=()
if [ -n "$APP_PROFILE" ]; then
  [ -f "$APP_PROFILE" ] || { echo "❌ 找不到 APP_PROFILE: ${APP_PROFILE}" >&2; exit 1; }
  cp "$APP_PROFILE" "$STAGE_APP/Contents/embedded.provisionprofile"
  cat > "build/app.entitlements" <<AENT
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>com.apple.security.application-groups</key><array><string>${APP_GROUP}</string></array>
</dict></plist>
AENT
  APP_SIGN_ARGS+=(--entitlements "build/app.entitlements")
else
  rm -f "build/app.entitlements"
fi
# 外层签名放到最后：必须等内容全部就位（尤其是 appex），否则签名封不住插件

# ---------- 桌面小组件（WidgetKit） ----------
WIDGET_NAME="PowerPulseWidget"
EXT_DIR="$STAGE_APP/Contents/PlugIns/$WIDGET_NAME.appex"
if [ -d SourcesWidget ]; then
  echo "🧩 编译小组件 ${WIDGET_NAME} ..."
  mkdir -p build/widget
  xcrun --sdk macosx swiftc -swift-version 5 -O -parse-as-library \
    -target arm64-apple-macos14.0 \
    -framework SwiftUI -framework WidgetKit \
    -Xlinker -e -Xlinker _NSExtensionMain \
    -o "build/widget/$WIDGET_NAME" \
    SourcesWidget/*.swift
  mkdir -p "$EXT_DIR/Contents/MacOS" "$EXT_DIR/Contents/Resources"
  cp "build/widget/$WIDGET_NAME" "$EXT_DIR/Contents/MacOS/$WIDGET_NAME"
  cat > "$EXT_DIR/Contents/Info.plist" <<WEOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$WIDGET_NAME</string>
    <key>CFBundleDisplayName</key><string>PowerPulse</string>
    <key>CFBundleIdentifier</key><string>com.autumnpants.powerpulse.widget</string>
    <key>CFBundleVersion</key><string>${BUILD_NUM}</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundlePackageType</key><string>XPC!</string>
    <key>CFBundleExecutable</key><string>$WIDGET_NAME</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>zh-Hans</string>
        <string>zh-Hant</string>
    </array>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSExtension</key>
    <dict>
        <key>NSExtensionPointIdentifier</key>
        <string>com.apple.widgetkit-extension</string>
    </dict>
$( [ "$WIDGET_HAS_GROUP" = "1" ] && printf '    <key>PowerPulseAppGroup</key><string>%s</string>\n' "$APP_GROUP" )
</dict>
</plist>
WEOF
  echo -n "XPC!????" > "$EXT_DIR/Contents/PkgInfo"

  # 生成小组件本地化描述
  mkdir -p "$EXT_DIR/Contents/Resources/zh-Hans.lproj" \
           "$EXT_DIR/Contents/Resources/zh-Hant.lproj" \
           "$EXT_DIR/Contents/Resources/en.lproj"
  cat > "$EXT_DIR/Contents/Resources/zh-Hans.lproj/Localizable.strings" <<'LOC_ZH_HANS'
"widget.description" = "电池电量、实时功率与充电器档位";
LOC_ZH_HANS
  cat > "$EXT_DIR/Contents/Resources/zh-Hant.lproj/Localizable.strings" <<'LOC_ZH_HANT'
"widget.description" = "電池電量、即時功率與充電器檔位";
LOC_ZH_HANT
  cat > "$EXT_DIR/Contents/Resources/en.lproj/Localizable.strings" <<'LOC_EN'
"widget.description" = "Battery level, live wattage, and charger tiers";
LOC_EN

  # 关键：widget 扩展必须始终带 app-sandbox entitlement（pluginkit 收录必需）
  # 仅在提供 WIDGET_PROFILE 时附加受限的 application-groups entitlement
  if [ -n "$WIDGET_PROFILE" ]; then
    [ -f "$WIDGET_PROFILE" ] || { echo "❌ 找不到 WIDGET_PROFILE: ${WIDGET_PROFILE}" >&2; exit 1; }
    cp "$WIDGET_PROFILE" "$EXT_DIR/Contents/embedded.provisionprofile"
    cat > "build/widget.entitlements" <<WENT
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>com.apple.security.app-sandbox</key><true/>
<key>com.apple.security.application-groups</key><array><string>${APP_GROUP}</string></array>
</dict></plist>
WENT
  else
    cat > "build/widget.entitlements" <<WENT
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>com.apple.security.app-sandbox</key><true/>
</dict></plist>
WENT
  fi

  # 清除 iCloud Drive / Finder 可能附带的扩展属性后再签名
  xattr -cr "$EXT_DIR"
  if [ "$IDENTITY" = "-" ]; then
    codesign --force --sign - --entitlements "build/widget.entitlements" "$EXT_DIR" \
      || { echo "❌ appex ad-hoc 签名失败" >&2; exit 1; }
  else
    codesign --force --options runtime --timestamp --sign "$IDENTITY" \
      --entitlements "build/widget.entitlements" "$EXT_DIR" \
      || { echo "❌ appex 签名失败" >&2; exit 1; }
  fi
  codesign --verify --strict "$EXT_DIR" \
    || { echo "❌ appex 签名校验失败" >&2; exit 1; }
fi

# ---------- 签名外层（顺序：先 appex 后 app，且不要 --deep） ----------
# 清理主包资源与 Info.plist 等上的扩展属性（保留已签名的 PlugIns 内部结构）
xattr -cr "$STAGE_APP/Contents/MacOS" "$STAGE_APP/Contents/Resources" 2>/dev/null || true
xattr -c "$STAGE_APP" "$STAGE_APP/Contents" "$STAGE_APP/Contents/Info.plist" "$STAGE_APP/Contents/PkgInfo" 2>/dev/null || true
[ -f "$STAGE_APP/Contents/embedded.provisionprofile" ] && xattr -c "$STAGE_APP/Contents/embedded.provisionprofile" 2>/dev/null || true
if [ "$IDENTITY" = "-" ]; then
  codesign --force --sign - ${APP_SIGN_ARGS[@]+"${APP_SIGN_ARGS[@]}"} "$STAGE_APP" \
    || { echo "❌ app ad-hoc 签名失败" >&2; exit 1; }
  echo "🔏 已用 ad-hoc 签名（对外分发仍会被 Gatekeeper 拦）"
else
  codesign --force --options runtime --timestamp --sign "$IDENTITY" \
    ${APP_SIGN_ARGS[@]+"${APP_SIGN_ARGS[@]}"} "$STAGE_APP" \
    || { echo "❌ app 签名失败" >&2; exit 1; }
  echo "🔏 已用 Developer ID 签名：${IDENTITY}"
fi
codesign --verify --deep --strict "$STAGE_APP" \
  || { echo "❌ app 签名校验失败" >&2; exit 1; }

# ---------- 可选：公证 ----------
if [ -n "$NOTARY_PROFILE" ]; then
  echo "📮 提交公证（profile: ${NOTARY_PROFILE}）..."
  rm -f build/notarize.zip
  ditto -c -k --norsrc --keepParent "$STAGE_APP" build/notarize.zip
  xcrun notarytool submit build/notarize.zip --keychain-profile "$NOTARY_PROFILE" --wait \
    || { echo "❌ 公证失败" >&2; exit 1; }
  xcrun stapler staple "$STAGE_APP" || { echo "❌ stapler 失败" >&2; exit 1; }
  spctl -a -vvv -t install "$STAGE_APP" 2>&1 | tail -2
  echo "✅ 公证并装订完成"
fi

# ---------- 可选：从干净的 /tmp 暂存包直接生成发布 zip（避免 iCloud Drive 写入 FinderInfo 破坏严格验签） ----------
if [ -n "$ZIP_OUT" ]; then
  mkdir -p "$(dirname "$ZIP_OUT")"
  rm -f "$ZIP_OUT"
  ditto -c -k --norsrc --keepParent "$STAGE_APP" "$ZIP_OUT"
  echo "📦 已生成干净发布包：${ZIP_OUT} ($(stat -f%z "$ZIP_OUT") bytes)"
fi

# 原子替换项目目录下的 PowerPulse.app
APP_TMP_DEST="$PROJECT_DIR/.${APP_NAME}.app.new.$$"
rm -rf "$APP_TMP_DEST"
ditto "$STAGE_APP" "$APP_TMP_DEST"
rm -rf "$APP_DIR"
mv "$APP_TMP_DEST" "$APP_DIR"

echo ""
echo "✅ 完成：${APP_DIR}"
echo "   安装：ditto \"${APP_DIR}\" \"/Applications/${APP_NAME}.app\" && open \"/Applications/${APP_NAME}.app\""
