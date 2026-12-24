#!/bin/bash
# ddy_close_workbuddy 回归：macOS 国际版/国内版按实际 .app 的 bundle id 优雅退出，失败仍回退信号。
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE_FILE="$ROOT/install.sh"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/ddy-intl-quit.XXXXXX")" || exit 1
trap 'rm -rf "$WORK"' EXIT

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf '  PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s%s\n' "$1" "${2:+ -- $2}"; }
check() { if eval "$2"; then ok "$1"; else bad "$1${3:+ -- $3}"; fi; }

bash -n "$SOURCE_FILE" || { echo "install.sh syntax error"; exit 1; }
export HOME="$WORK/home"
mkdir -p "$HOME/Applications"
DDY_INFINITE_USER="$(id -un)" || exit 1
export DDY_INFINITE_USER

# shellcheck source=/dev/null
source "$SOURCE_FILE"

make_app() {
    local app="$1" bundle_id="$2" bundle_name="$3"
    mkdir -p "$app/Contents"
    python3 - "$app/Contents/Info.plist" "$bundle_id" "$bundle_name" <<'PYPLIST'
import plistlib, sys
path, bundle_id, name = sys.argv[1:4]
with open(path, "wb") as fh:
    plistlib.dump({"CFBundleIdentifier": bundle_id, "CFBundleName": name}, fh, fmt=plistlib.FMT_XML)
PYPLIST
}

INTL_APP="$HOME/Applications/WorkBuddy AI.app"
CN_APP="$HOME/Applications/WorkBuddy.app"
NO_PLIST_APP="$HOME/Applications/WorkBuddyNoPlist.app"
make_app "$INTL_APP" "com.workbuddy.workbuddy-ai" "WorkBuddy AI"
make_app "$CN_APP" "com.workbuddy.workbuddy" "WorkBuddy"
mkdir -p "$NO_PLIST_APP/Contents"

OS_LOG="$WORK/osascript.log"
SIG_LOG="$WORK/signals.log"
RUNNING=0
EXPECT_ID=""
APP_UNDER_TEST=""

# 固定按 macOS 分支测试；只替换系统边界，不触碰真实客户端。
uname() { printf '%s\n' Darwin; }
sleep() { :; }
ddy_workbuddy_app_path() { printf '%s\n' "$APP_UNDER_TEST"; }
ddy_workbuddy_running() { [ "$RUNNING" -eq 1 ]; }
ddy_signal_workbuddy() { printf '%s\n' "$1" >> "$SIG_LOG"; RUNNING=0; }
osascript() {
    printf '%s\n' "$*" >> "$OS_LOG"
    case "$*" in
        *"$EXPECT_ID"*) RUNNING=0 ;;
    esac
    return 0
}

run_close() {
    : > "$OS_LOG"
    : > "$SIG_LOG"
    RUNNING=1
    ddy_close_workbuddy "$(id -un)" >/dev/null 2>&1
    return $?
}

echo "== macOS 国际版 / 国内版优雅退出 =="
APP_UNDER_TEST="$INTL_APP"
EXPECT_ID='tell application id "com.workbuddy.workbuddy-ai" to quit'
run_close
RC=$?
check "国际版：退出码 0" "[ $RC -eq 0 ]"
check "国际版：按 bundle id 发送 AppleEvent" "grep -Fq '$EXPECT_ID' '$OS_LOG'"
check "国际版：不再向不存在的 WorkBuddy 名称发事件" "! grep -Fq 'tell application \"WorkBuddy\"' '$OS_LOG'"
check "国际版：优雅退出成功时不发 TERM/KILL" "[ ! -s '$SIG_LOG' ]"

APP_UNDER_TEST="$CN_APP"
EXPECT_ID='tell application id "com.workbuddy.workbuddy" to quit'
run_close
RC=$?
check "国内版：退出码 0" "[ $RC -eq 0 ]"
check "国内版：按实际 bundle id 发送 AppleEvent" "grep -Fq '$EXPECT_ID' '$OS_LOG'"
check "国内版：优雅退出成功时不发 TERM/KILL" "[ ! -s '$SIG_LOG' ]"

echo "== 清单不可读时回退旧名称；AppleEvent 无效时回退信号 =="
APP_UNDER_TEST="$NO_PLIST_APP"
EXPECT_ID='tell application "WorkBuddy" to quit'
run_close
RC=$?
check "无 Info.plist：回退旧应用名" "[ $RC -eq 0 ] && grep -Fq '$EXPECT_ID' '$OS_LOG'"

APP_UNDER_TEST="$INTL_APP"
EXPECT_ID='__never_matches__'
run_close
RC=$?
check "AppleEvent 未关闭客户端：仍回退 TERM 并成功" "[ $RC -eq 0 ] && grep -Fxq TERM '$SIG_LOG'"

echo ""
printf '通过 %d 项，失败 %d 项\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
