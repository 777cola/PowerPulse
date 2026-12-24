#!/usr/bin/env bash
# PowerPulse 一行安装
#
#   curl -fsSL https://raw.githubusercontent.com/777cola/PowerPulse/main/install.sh | bash
#
# 为什么不用浏览器下载：浏览器会给文件打 com.apple.quarantine 标记，
# 没公证的 App 第一次打开就会被 Gatekeeper 拦。curl 下载不带这个标记，
# 装完直接就能开，一次弹窗都没有。

set -euo pipefail

REPO="777cola/PowerPulse"
APP="PowerPulse.app"
DEST="/Applications/$APP"
DEST_DIR="$(dirname "$DEST")"
TMP="$(mktemp -d)"
DEST_TMP=""
cleanup() {
  local rc=$?
  rm -rf "$TMP" "${DEST_TMP:-}"
  exit "$rc"
}
trap cleanup EXIT

say() { printf '\033[1m%s\033[0m\n' "$*"; }
err() { printf '%s\n' "$*" >&2; }

say "→ 查询最新版本"
URL="$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" 2>/dev/null \
  | grep -o '"browser_download_url": *"[^"]*\.zip"' \
  | head -1 | cut -d'"' -f4 || true)"

# api.github.com 不通时，退一步从 release 页面抓
if [ -z "$URL" ]; then
  TAG="$(curl -fsSL "https://github.com/$REPO/releases/latest" 2>/dev/null \
    | grep -o '/releases/tag/[^"]*' | head -1 | sed 's#.*/tag/##' || true)"
  [ -n "${TAG:-}" ] && URL="https://github.com/$REPO/releases/download/$TAG/PowerPulse-${TAG#v}.zip"
fi

if [ -z "$URL" ]; then
  err "取不到下载地址。手动安装：https://github.com/$REPO/releases/latest"
  exit 1
fi

say "→ 下载 $(basename "$URL")"
curl -fL --progress-bar "$URL" -o "$TMP/p.zip"
if [ ! -s "$TMP/p.zip" ]; then
  err "下载失败或压缩包为空：${URL}"
  exit 1
fi

say "→ 解压"
ditto -x -k "$TMP/p.zip" "$TMP/out"
SRC="$(find "$TMP/out" -maxdepth 2 -name "$APP" -type d | head -1 || true)"
if [ -z "$SRC" ] || [ ! -x "$SRC/Contents/MacOS/PowerPulse" ]; then
  err "压缩包里没找到有效的 ${APP}"
  exit 1
fi

# 检查目标目录写权限，避免删掉旧包或安装中途失败
if [ ! -w "$DEST_DIR" ] || { [ -e "$DEST" ] && [ ! -w "$DEST" ]; }; then
  err "没有权限写入 ${DEST}（请使用 sudo 运行或检查 /Applications 权限）"
  exit 1
fi

if pgrep -x PowerPulse >/dev/null 2>&1; then
  say "→ 关掉正在运行的旧版本"
  osascript -e 'quit app "PowerPulse"' 2>/dev/null || true
  for _ in $(seq 1 10); do
    pgrep -x PowerPulse >/dev/null 2>&1 || break
    sleep 0.5
  done
  if pgrep -x PowerPulse >/dev/null 2>&1; then
    pkill -x PowerPulse 2>/dev/null || true
    for _ in $(seq 1 6); do
      pgrep -x PowerPulse >/dev/null 2>&1 || break
      sleep 0.5
    done
  fi
fi

say "→ 安装到 /Applications"
DEST_TMP="${DEST_DIR}/.${APP}.new.$$"
rm -rf "$DEST_TMP"
ditto "$SRC" "$DEST_TMP"
# curl 下载本来就没有隔离标记，这里只是兜底（例如被代理软件重新打过标）
xattr -dr com.apple.quarantine "$DEST_TMP" 2>/dev/null || true

if [ -e "$DEST" ]; then
  rm -rf "$DEST"
fi
mv "$DEST_TMP" "$DEST"
DEST_TMP=""

VER="$(defaults read "$DEST/Contents/Info" CFBundleShortVersionString 2>/dev/null || echo "?")"
say "✓ PowerPulse ${VER} 已安装，正在启动"
open "$DEST"
