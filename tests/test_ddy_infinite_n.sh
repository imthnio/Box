#!/bin/bash
# Workbuddy开启无限N 回归测试：不联网、不触碰真实 WorkBuddy，仅用假上游 + 假补丁器验证完整编排。
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE_FILE="$ROOT/install.sh"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/ddy-tests.XXXXXX")" || exit 1
trap 'rm -rf "$WORK"' EXIT

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf '  \033[32mPASS\033[0m %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf '  \033[31mFAIL\033[0m %s\n' "$1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1${3:+ -- $3}"; fi; }

bash -n "$SOURCE_FILE" || { echo "install.sh syntax error"; exit 1; }
export HOME="$WORK/home"
mkdir -p "$HOME"
DDY_INFINITE_USER="$(id -un)" || exit 1
export DDY_INFINITE_USER
export DDY_INFINITE_NO_RESTART=0
unset DDY_INFINITE_HOME DDY_INFINITE_STATE DDY_INFINITE_PYTHON DDY_INFINITE_ASSUME_YES 2>/dev/null || true

# shellcheck source=/dev/null
source "$SOURCE_FILE"

echo "== 静态接线与解析 =="
check "菜单包含 15. Workbuddy开启无限N" "grep -q 'echo \"15\\. Workbuddy开启无限N\"' '$SOURCE_FILE'"
check "菜单 case 15 直接调用 manage_ddy_infinite_n" "grep -q '^            15) manage_ddy_infinite_n' '$SOURCE_FILE'"
check "命令分发包含 ddy 别名" "grep -q '^        ddy|Workbuddy开启无限N|' '$SOURCE_FILE'"
check "macOS 重启 WorkBuddy 前清除 ELECTRON_RUN_AS_NODE/NODE_OPTIONS" "grep -q 'env -u ELECTRON_RUN_AS_NODE -u NODE_OPTIONS open' '$SOURCE_FILE'"
check "数组下标切片兼容 bash 3.2（无 mapfile/关联数组）" "! grep -qE 'declare -A|mapfile|readarray' '$SOURCE_FILE'"
check "版本解析失败返回非零" "! ddy_source_version /nonexistent-ddy-dir >/dev/null 2>&1"
mkdir -p "$WORK/ver/wb_patcher"
printf 'PATCHER_VERSION = "v9.9"\n' > "$WORK/ver/wb_patcher/runtime.py"
check "版本解析回退 runtime.py" "[ \"\$(ddy_source_version '$WORK/ver')\" = 'v9.9' ]"
check "当前非 root 用户解析为自身" "[ \"\$(ddy_target_user)\" = \"\$(id -un)\" ]"
check "HOME 被尊重为当前用户家目录" "[ \"\$(ddy_target_home \"\$(id -un)\")\" = '$HOME' ]"

echo "== 界面徽标注入助手（隔离夹具） =="
BADGE_HELPER_STATE="$WORK/badge-helper-state"
BADGE_ASSETS="$WORK/FakeWorkBuddy.app/Contents/Resources/app.asar.unpacked/renderer/assets"
mkdir -p "$BADGE_ASSETS"
python3 - "$BADGE_ASSETS/rolldown-runtime-TEST.js" <<'PYRUNTIME'
import sys
open(sys.argv[1], "wb").write((b"var ddyFixture=1;").ljust(1413, b" "))
PYRUNTIME
cp "$BADGE_ASSETS/rolldown-runtime-TEST.js" "$WORK/badge-original.js"
printf '%s' 'leave me alone' > "$BADGE_ASSETS/other-file.js"
cp "$BADGE_ASSETS/other-file.js" "$WORK/other-original.js"
# 合成最小 Electron ASAR + Info.plist：验证只改外部 runtime 不够，helper 必须同步 header size/SHA256 与 Info.plist 头部哈希。
python3 - "$BADGE_ASSETS" <<'PYASAR'
import hashlib, json, os, plistlib, struct, sys
assets = sys.argv[1]
runtime = os.path.join(assets, "rolldown-runtime-TEST.js")
data = open(runtime, "rb").read(); digest = hashlib.sha256(data).hexdigest()
header = {"files": {"renderer": {"files": {"assets": {"files": {"rolldown-runtime-TEST.js": {"size": len(data), "unpacked": True, "integrity": {"algorithm": "SHA256", "hash": digest, "blockSize": 4194304, "blocks": [digest]}}}}}}, "dummy.txt": {"size": 9, "offset": "0"}}}
raw = json.dumps(header, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
res = os.path.dirname(os.path.dirname(os.path.dirname(assets)))
asar = os.path.join(res, "app.asar")
with open(asar, "wb") as fh:
    fh.write(struct.pack("<IIII", 4, len(raw) + 8, len(raw) + 4, len(raw))); fh.write(raw); fh.write(b"PACKED_OK")
info = os.path.join(os.path.dirname(res), "Info.plist")
with open(info, "wb") as fh:
    plistlib.dump({"CFBundleIdentifier": "com.test.fake", "ElectronAsarIntegrity": {"Resources/app.asar": {"algorithm": "SHA256", "hash": hashlib.sha256(raw).hexdigest()}}}, fh, fmt=plistlib.FMT_BINARY, sort_keys=False)
PYASAR
cp "$WORK/FakeWorkBuddy.app/Contents/Resources/app.asar" "$WORK/asar-original.bin"
cp "$WORK/FakeWorkBuddy.app/Contents/Info.plist" "$WORK/info-original.plist"
ddy_prepare_badge_helper "$BADGE_HELPER_STATE"
check "徽标助手已写入状态目录" "[ -s '$BADGE_HELPER_STATE/ddy-badge.py' ]"
check "未注入时 status=off" "[ \"\$(python3 '$BADGE_HELPER_STATE/ddy-badge.py' status '$BADGE_ASSETS')\" = off ]"
python3 "$BADGE_HELPER_STATE/ddy-badge.py" apply "$BADGE_ASSETS" > /dev/null
check "注入后状态目录外 runtime 含开始/结束哨兵与中文标识" "grep -q '__DDY_INFINITE_N_BADGE_START__' '$BADGE_ASSETS/rolldown-runtime-TEST.js' && grep -q '__DDY_INFINITE_N_BADGE_END__' '$BADGE_ASSETS/rolldown-runtime-TEST.js' && grep -q 'Workbuddy开启无限N 已开启' '$BADGE_ASSETS/rolldown-runtime-TEST.js'"
check "徽标不拦截鼠标点击" "grep -q 'setProperty(\"pointer-events\", \"none\", \"important\")' '$BADGE_ASSETS/rolldown-runtime-TEST.js'"
check "徽标模仿 dp∞N：浅绿半透明底/绿边/6px圆角/11px字/绿色6px圆点" "grep -q 'rgba(34, 197, 94, 0.1)' '$BADGE_ASSETS/rolldown-runtime-TEST.js' && grep -q 'rgba(34, 197, 94, 0.4)' '$BADGE_ASSETS/rolldown-runtime-TEST.js' && grep -q 'setProperty(\"border-radius\", \"6px\", \"important\")' '$BADGE_ASSETS/rolldown-runtime-TEST.js' && grep -q 'setProperty(\"font-size\", \"11px\", \"important\")' '$BADGE_ASSETS/rolldown-runtime-TEST.js' && grep -q 'setProperty(\"width\", \"6px\", \"important\")' '$BADGE_ASSETS/rolldown-runtime-TEST.js' && grep -q '#22c55e' '$BADGE_ASSETS/rolldown-runtime-TEST.js'"
check "徽标作为 conversation-list-tabs 的原生 flex 子项插在发现下方、参与排版不覆盖 UI" "grep -q 'conversation-list-tabs' '$BADGE_ASSETS/rolldown-runtime-TEST.js' && grep -q 'setProperty(\"order\", \"100\", \"important\")' '$BADGE_ASSETS/rolldown-runtime-TEST.js' && grep -q 'setProperty(\"position\", \"static\", \"important\")' '$BADGE_ASSETS/rolldown-runtime-TEST.js' && grep -q 'host.appendChild(el)' '$BADGE_ASSETS/rolldown-runtime-TEST.js' && ! grep -q 'setProperty(\"position\", \"fixed\", \"important\")' '$BADGE_ASSETS/rolldown-runtime-TEST.js'"
python3 - "$BADGE_ASSETS" "$WORK/badge-original.js" <<'PYASARCHECK'
import hashlib, json, os, plistlib, struct, sys
assets, orig = sys.argv[1:]
res = os.path.dirname(os.path.dirname(os.path.dirname(assets))); asar = os.path.join(res, "app.asar"); info = os.path.join(os.path.dirname(res), "Info.plist")
data = open(os.path.join(assets, "rolldown-runtime-TEST.js"), "rb").read(); digest = hashlib.sha256(data).hexdigest()
with open(asar, "rb") as fh:
    first = fh.read(16); a, hp, pl, js = struct.unpack("<IIII", first); raw = fh.read(js); packed = fh.read()
header = json.loads(raw); entry = header["files"]["renderer"]["files"]["assets"]["files"]["rolldown-runtime-TEST.js"]
assert entry["size"] == len(data) and entry["integrity"]["hash"] == digest and entry["integrity"]["blocks"] == [digest], entry
assert packed == b"PACKED_OK"
assert plistlib.load(open(info, "rb"))["ElectronAsarIntegrity"]["Resources/app.asar"]["hash"] == hashlib.sha256(raw).hexdigest()
assert len(first + raw) - 16 == js, "header JSON must stay same length"
PYASARCHECK
check "注入后 app.asar 头部 size/SHA256/blocks 与实际 runtime 一致、Info.plist header 哈希同步、packed 数据未动" "[ $? -eq 0 ]"
check "注入后 status=on" "[ \"\$(python3 '$BADGE_HELPER_STATE/ddy-badge.py' status '$BADGE_ASSETS')\" = on ]"
check "同目录其他资源未被改动" "cmp -s '$BADGE_ASSETS/other-file.js' '$WORK/other-original.js'"
BADGE_SIZE_ONE="$(wc -c < "$BADGE_ASSETS/rolldown-runtime-TEST.js" | tr -d ' ')"
python3 "$BADGE_HELPER_STATE/ddy-badge.py" apply "$BADGE_ASSETS" > /dev/null
BADGE_SIZE_TWO="$(wc -c < "$BADGE_ASSETS/rolldown-runtime-TEST.js" | tr -d ' ')"
check "重复注入幂等：字节数与哨兵数量不变" "[ '$BADGE_SIZE_ONE' -eq '$BADGE_SIZE_TWO' ] && [ \"\$(grep -o '__DDY_INFINITE_N_BADGE_START__' '$BADGE_ASSETS/rolldown-runtime-TEST.js' | wc -l | tr -d ' ')\" = 1 ]"
python3 "$BADGE_HELPER_STATE/ddy-badge.py" remove "$BADGE_ASSETS" > /dev/null
check "移除后逐字节还原原 runtime" "cmp -s '$BADGE_ASSETS/rolldown-runtime-TEST.js' '$WORK/badge-original.js'"
check "移除后 app.asar header 与 Info.plist 均恢复原始哈希/大小（含 packed 数据整文件一致）" "cmp -s '$WORK/FakeWorkBuddy.app/Contents/Resources/app.asar' '$WORK/asar-original.bin' && cmp -s '$WORK/FakeWorkBuddy.app/Contents/Info.plist' '$WORK/info-original.plist'"
check "移除后 status=off" "[ \"\$(python3 '$BADGE_HELPER_STATE/ddy-badge.py' status '$BADGE_ASSETS')\" = off ]"
python3 "$BADGE_HELPER_STATE/ddy-badge.py" remove "$BADGE_ASSETS" > /dev/null
check "重复移除不破坏原文件" "cmp -s '$BADGE_ASSETS/rolldown-runtime-TEST.js' '$WORK/badge-original.js'"
check "非 runtime 目录/缺失目录明确失败" "! python3 '$BADGE_HELPER_STATE/ddy-badge.py' apply '$WORK/no-such-assets' >/dev/null 2>&1"

# 隔离预检、进程、重启、徽标、重签名与后台守护；真实补丁器源码检查由下方假下载器提供
ddy_preflight_workbuddy() { return 0; }
RUNNING=0
CLOSE_CALLS=0
LAUNCH_CALLS=0
RESIGN_CALLS=0
BADGE_ACTIVE=0
BADGE_APPLY_CALLS=0
BADGE_REMOVE_CALLS=0
WATCH_INSTALL_CALLS=0
WATCH_REMOVE_CALLS=0
ddy_workbuddy_app_path() { printf '%s\n' "$WORK/FakeWorkBuddy.app"; }
ddy_prepare_badge_helper() { return 0; }
ddy_badge_active() { [ "$BADGE_ACTIVE" -eq 1 ]; }
ddy_badge_status_text() {
    if [ "$BADGE_ACTIVE" -eq 1 ]; then printf '%s\n' '已显示（WorkBuddy 左侧栏「最近」上方的标注位置常驻「Workbuddy开启无限N 已开启」）'; else printf '%s\n' '未显示（尚未部署或已还原）'; fi
}
ddy_badge_apply() {
    BADGE_APPLY_CALLS=$((BADGE_APPLY_CALLS + 1))
    if [ "${BADGE_APPLY_FAIL:-0}" = "1" ]; then return 1; fi
    BADGE_ACTIVE=1
    return 0
}
ddy_badge_remove() {
    BADGE_REMOVE_CALLS=$((BADGE_REMOVE_CALLS + 1))
    if [ "${BADGE_REMOVE_FAIL:-0}" = "1" ]; then return 1; fi
    BADGE_ACTIVE=0
    return 0
}
ddy_resign_macos() { RESIGN_CALLS=$((RESIGN_CALLS + 1)); return 0; }
ddy_watch_install() { WATCH_INSTALL_CALLS=$((WATCH_INSTALL_CALLS + 1)); return 0; }
ddy_watch_remove() { WATCH_REMOVE_CALLS=$((WATCH_REMOVE_CALLS + 1)); return 0; }
ddy_watch_status_text() { printf '%s\n' '已开启（测试桩）'; }
ddy_workbuddy_running() { [ "$RUNNING" -eq 1 ]; }
ddy_close_workbuddy() { CLOSE_CALLS=$((CLOSE_CALLS + 1)); RUNNING=0; return 0; }
ddy_launch_workbuddy() {
    if [ "${DDY_INFINITE_NO_RESTART:-0}" = "1" ]; then return 0; fi
    LAUNCH_CALLS=$((LAUNCH_CALLS + 1))
    return 0
}

REMOTE_VER="v9.9"
REMOTE_COMMIT="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
DOWNLOAD_CALLS=0
ddy_fetch_remote_version() { [ "${NET_DOWN:-0}" = "1" ] && return 1; printf '%s\n' "$REMOTE_VER"; }
ddy_fetch_remote_commit() { [ "${NET_DOWN:-0}" = "1" ] && return 1; printf '%s\n' "$REMOTE_COMMIT"; }
ddy_download_snapshot() {
    local dest="$1" state_dir="$2" commit="$3" ref="$4" version="$5"
    [ "$6" = "$DDY_INFINITE_USER" ] || return 1
    DOWNLOAD_CALLS=$((DOWNLOAD_CALLS + 1))
    mkdir -p "$dest/wb_patcher" "$state_dir" || return 1
    if [ -d "$dest" ] && [ -f "$dest/batch_patch_prompts.py" ]; then
        mkdir -p "$state_dir/backups"
        cp -R "$dest" "$state_dir/backups/tools-$DOWNLOAD_CALLS-$$" || return 1
    fi
    : > "$dest/custom_input.txt"
    : > "$dest/macos_resign.sh"
    : > "$dest/wb_patcher/__init__.py"
    cat > "$dest/batch_patch_prompts.py" <<PYEOF
import json
import os
import sys

PATCHER_VERSION = "$version"
args = sys.argv[1:]
with open(os.environ["DdyArgsLog"], "a", encoding="utf-8") as fh:
    fh.write(" ".join(args) + "\n")

if "--json-report" in args:
    idx = args.index("--json-report")
    report_path = args[idx + 1] if idx + 1 < len(args) else ""
else:
    report_path = ""

dry = "--dry-run" in args
verify = "--verify" in args
restore = "--restore" in args
forced_fail = os.environ.get("DdyFakeFail", "0") == "1"
rails = [
    {"code": "R1", "name": "fixture-main", "ok": (not dry) and not forced_fail, "detail": "fixture"},
    {"code": "R2", "name": "fixture-reminder", "ok": (not dry) and not forced_fail, "detail": "fixture"},
]
if report_path:
    with open(report_path, "w", encoding="utf-8") as fh:
        json.dump({"patcher": PATCHER_VERSION, "rails": rails}, fh)
if forced_fail:
    print("fixture simulated failure")
    sys.exit(1)
if restore:
    print("fixture restored")
elif verify:
    print("fixture verified")
elif dry:
    print("fixture dry-run (no writes)")
    sys.exit(1)  # 与真实上游一致：预演不落盘，真实文件仍未覆盖时返回 1
else:
    print("fixture deployed")
sys.exit(0)
PYEOF
    printf 'SOURCE_REPO=%s\nSOURCE_REF=%s\nSOURCE_COMMIT=%s\nSOURCE_VERSION=%s\n' "$(ddy_upstream_repo)" "$ref" "$commit" "$version" > "$dest/.box-source"
    return 0
}

export DdyArgsLog="$WORK/args.log"
: > "$DdyArgsLog"
REPORT_SCRIPT="$WORK/report.json"
printf '{"patcher":"v9.9","rails":[{"code":"R1","ok":true}]}\n' > "$REPORT_SCRIPT"

echo "== 报告解析 =="
check "合法报告返回成功" "ddy_report_summary python3 '$REPORT_SCRIPT' v9.9 >/dev/null"
check "报告版本不符返回失败" "! ddy_report_summary python3 '$REPORT_SCRIPT' v8.0 >/dev/null 2>&1"
printf '{broken' > "$WORK/broken.json"
check "损坏报告返回失败" "! ddy_report_summary python3 '$WORK/broken.json' v9.9 >/dev/null 2>&1"

echo "== 首次选择：自动安装 + 注入 + 校验 + 重启 =="
manage_ddy_infinite_n > "$WORK/first.out" 2>&1
FIRST_RC=$?
check "无参数默认全自动运行成功" "[ '$FIRST_RC' -eq 0 ]" "rc=$FIRST_RC"
check "默认目录：补丁器缓存已生成" "[ -f '$HOME/.local/share/fuwuqi/ddy-infinite-n/batch_patch_prompts.py' ]"
check "默认目录：状态文件已生成" "[ -f '$HOME/.local/state/fuwuqi/ddy-infinite-n/state' ]"
check "首次下载了上游快照" "[ '$DOWNLOAD_CALLS' -eq 1 ]"
check "自动关闭并自动重启客户端各一次" "[ '$CLOSE_CALLS' -eq 1 ] && [ '$LAUNCH_CALLS' -eq 1 ]"
check "调用上游时带 --auto --require-closed --verbose --json-report" "grep -q -- '--auto --require-closed --verbose --json-report' '$DdyArgsLog'"
check "状态写入 deployed" "grep -q '^LAST_RESULT=deployed$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "状态记录上游版本 v9.9" "grep -q '^PATCHER_VERSION=v9.9$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "状态记录上游提交" "grep -q '^UPSTREAM_COMMIT=$REMOTE_COMMIT$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "JSON 校验报告落盘" "[ -s '$HOME/.local/state/fuwuqi/ddy-infinite-n/report.json' ]"
check "运行日志落盘" "[ -s '$HOME/.local/state/fuwuqi/ddy-infinite-n/run.log' ]"
check "成功输出下一步提示" "grep -q '新建会话' '$WORK/first.out'"
check "首次注入 WorkBuddy 界面徽标一次" "[ '$BADGE_APPLY_CALLS' -eq 1 ] && [ '$BADGE_ACTIVE' -eq 1 ]"
check "成功输出界面标识已显示" "grep -q '界面标识已显示：WorkBuddy 左侧栏「发现」与「最近」之间以原生状态条显示' '$WORK/first.out'"
check "状态记录已部署版本 DEPLOYED_REV" "grep -q '^DEPLOYED_REV=$REMOTE_COMMIT$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "状态记录 AUTO_UPDATE=active" "grep -q '^AUTO_UPDATE=active$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "成功部署后安装后台自动更新守护一次" "[ '$WATCH_INSTALL_CALLS' -eq 1 ]"

echo "== 再次选择：版本/提交未变不重复下载，但仍执行注入 =="
manage_ddy_infinite_n > "$WORK/second.out" 2>&1
SECOND_RC=$?
check "第二次全自动运行成功" "[ '$SECOND_RC' -eq 0 ]"
check "未重复下载同一提交" "[ '$DOWNLOAD_CALLS' -eq 1 ]"
check "仍再次关闭并重启客户端" "[ '$CLOSE_CALLS' -eq 2 ] && [ '$LAUNCH_CALLS' -eq 2 ]"
check "输出补丁器已是最新" "grep -q '补丁器已是最新版本 v9.9' '$WORK/second.out'"

echo "== 同版本上游新提交：自动更新并保留旧工具备份 =="
REMOTE_COMMIT="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
manage_ddy_infinite_n > "$WORK/commit.out" 2>&1
COMMIT_RC=$?
check "同版本新提交触发更新并成功注入" "[ '$COMMIT_RC' -eq 0 ] && [ '$DOWNLOAD_CALLS' -eq 2 ]"
check "状态提交更新为 bbbb…" "grep -q '^UPSTREAM_COMMIT=$REMOTE_COMMIT$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "旧补丁器源码已备份" "find '$HOME/.local/state/fuwuqi/ddy-infinite-n/backups' -maxdepth 1 -type d -name 'tools-*' | grep -q ."
check "提示同版本有新提交" "grep -q '上游同版本有新提交' '$WORK/commit.out'"

echo "== 只读预演：不关闭、不重启；报告完整即流程成功 =="
CLOSE_BEFORE=$CLOSE_CALLS
LAUNCH_BEFORE=$LAUNCH_CALLS
BADGE_APPLY_BEFORE=$BADGE_APPLY_CALLS
BADGE_REMOVE_BEFORE=$BADGE_REMOVE_CALLS
WATCH_INSTALL_BEFORE=$WATCH_INSTALL_CALLS
WATCH_REMOVE_BEFORE=$WATCH_REMOVE_CALLS
manage_ddy_infinite_n --dry-run > "$WORK/dry.out" 2>&1
DRY_RC=$?
check "预演返回成功（上游因不落盘返回 1 也能正确识别）" "[ '$DRY_RC' -eq 0 ]"
check "预演未关闭客户端" "[ '$CLOSE_CALLS' -eq '$CLOSE_BEFORE' ]"
check "预演未自动重启" "[ '$LAUNCH_CALLS' -eq '$LAUNCH_BEFORE' ]"
check "预演不改界面徽标、不装/卸后台守护" "[ '$BADGE_APPLY_CALLS' -eq '$BADGE_APPLY_BEFORE' ] && [ '$BADGE_REMOVE_CALLS' -eq '$BADGE_REMOVE_BEFORE' ] && [ '$WATCH_INSTALL_CALLS' -eq '$WATCH_INSTALL_BEFORE' ] && [ '$WATCH_REMOVE_CALLS' -eq '$WATCH_REMOVE_BEFORE' ] && [ '$BADGE_ACTIVE' -eq 1 ]"
check "预演调用带 --dry-run 且无 --require-closed" "tail -n 1 '$DdyArgsLog' | grep -q -- '--auto --dry-run --verbose' && ! tail -n 1 '$DdyArgsLog' | grep -q -- '--require-closed'"
check "预演状态为 dry-run" "grep -q '^LAST_RESULT=dry-run$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "预演输出摘要说明待处理轨道" "grep -q '待处理轨道：R1, R2' '$WORK/dry.out'"
check "预演日志已生成" "[ -s '$HOME/.local/state/fuwuqi/ddy-infinite-n/dry-run.log' ]"

echo "== 失败路径：返回非零、记录 failed；--no-restart 时不自动启动 =="
RUNNING=1
BADGE_APPLY_BEFORE=$BADGE_APPLY_CALLS
BADGE_REMOVE_BEFORE=$BADGE_REMOVE_CALLS
RESIGN_BEFORE=$RESIGN_CALLS
export DdyFakeFail=1
manage_ddy_infinite_n --no-restart > "$WORK/fail.out" 2>&1
FAIL_RC=$?
unset DdyFakeFail
check "注入失败返回非零" "[ '$FAIL_RC' -ne 0 ]"
check "状态写入 failed" "grep -q '^LAST_RESULT=failed$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "--no-restart 即使失败也不自动重启" "[ '$RUNNING' -eq 0 ] && [ '$LAUNCH_CALLS' -eq '$LAUNCH_BEFORE' ]"
check "失败输出给出日志与还原提示" "grep -q 'fuwuqi ddy --restore' '$WORK/fail.out'"
check "失败时撤销本次界面徽标并重新封章" "[ '$BADGE_APPLY_CALLS' -eq $((BADGE_APPLY_BEFORE + 1)) ] && [ '$BADGE_REMOVE_CALLS' -eq $((BADGE_REMOVE_BEFORE + 1)) ] && [ '$RESIGN_CALLS' -eq $((RESIGN_BEFORE + 1)) ] && [ '$BADGE_ACTIVE' -eq 0 ]"
check "失败不会覆盖上次成功的 DEPLOYED_REV" "grep -q '^DEPLOYED_REV=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"

echo "== 失败路径（默认自动重启）：原来开着的客户端会被重新拉起 =="
unset DDY_INFINITE_NO_RESTART 2>/dev/null || true
RUNNING=1
BEFORE_CLOSE=$CLOSE_CALLS
BEFORE_LAUNCH=$LAUNCH_CALLS
export DdyFakeFail=1
manage_ddy_infinite_n > "$WORK/fail-relaunch.out" 2>&1
FAIL_RELAUNCH_RC=$?
unset DdyFakeFail
check "默认失败仍返回非零并记录 failed" "[ '$FAIL_RELAUNCH_RC' -ne 0 ] && grep -q '^LAST_RESULT=failed$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "失败前自动关闭、失败后恢复启动原客户端" "[ '$CLOSE_CALLS' -eq $((BEFORE_CLOSE + 1)) ] && [ '$LAUNCH_CALLS' -eq $((BEFORE_LAUNCH + 1)) ]"

echo "== --no-restart 成功路径：自动关闭但不自动启动 =="
RUNNING=1
BEFORE_CLOSE=$CLOSE_CALLS
BEFORE_LAUNCH=$LAUNCH_CALLS
manage_ddy_infinite_n --no-restart > "$WORK/norestart.out" 2>&1
NR_RC=$?
check "带 --no-restart 注入成功" "[ '$NR_RC' -eq 0 ]"
check "仍自动关闭客户端" "[ '$CLOSE_CALLS' -eq $((BEFORE_CLOSE + 1)) ]"
check "未自动重启客户端" "[ '$LAUNCH_CALLS' -eq '$BEFORE_LAUNCH' ]"
check "状态回到 deployed" "grep -q '^LAST_RESULT=deployed$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
unset DDY_INFINITE_NO_RESTART 2>/dev/null || true

echo "== 只读校验：不改变上次运行结果，不关/不启客户端 =="
RUNNING=1
BEFORE_CLOSE=$CLOSE_CALLS
BEFORE_LAUNCH=$LAUNCH_CALLS
manage_ddy_infinite_n --verify > "$WORK/verify.out" 2>&1
VERIFY_RC=$?
check "verify 成功" "[ '$VERIFY_RC' -eq 0 ]"
check "verify 调用带 --verify --verbose --json-report" "tail -n 1 '$DdyArgsLog' | grep -q -- '--verify --verbose --json-report'"
check "verify 不关闭也不重启客户端" "[ '$CLOSE_CALLS' -eq '$BEFORE_CLOSE' ] && [ '$LAUNCH_CALLS' -eq '$BEFORE_LAUNCH' ]"
check "verify 保留 LAST_RESULT=deployed" "grep -q '^LAST_RESULT=deployed$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "verify 输出校验通过" "grep -q '校验通过' '$WORK/verify.out'"

echo "== 恢复官方原版：自动关闭 → 上游 --restore → 自动重启 =="
RUNNING=1
BEFORE_CLOSE=$CLOSE_CALLS
BEFORE_LAUNCH=$LAUNCH_CALLS
BEFORE_BADGE_REMOVE=$BADGE_REMOVE_CALLS
BEFORE_WATCH_REMOVE=$WATCH_REMOVE_CALLS
manage_ddy_infinite_n --restore > "$WORK/restore.out" 2>&1
RES_RC=$?
check "restore 成功" "[ '$RES_RC' -eq 0 ]"
check "restore 调用只带 --restore --verbose" "tail -n 1 '$DdyArgsLog' | grep -q -- '--restore --verbose' && ! tail -n 1 '$DdyArgsLog' | grep -q -- '--auto'"
check "restore 自动关闭并重启" "[ '$CLOSE_CALLS' -eq $((BEFORE_CLOSE + 1)) ] && [ '$LAUNCH_CALLS' -eq $((BEFORE_LAUNCH + 1)) ]"
check "restore 状态为 restored 且清空旧报告路径" "grep -q '^LAST_RESULT=restored$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state' && grep -q '^REPORT_PATH=$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "restore 移除界面标识并恢复原字节" "[ '$BADGE_REMOVE_CALLS' -eq $((BEFORE_BADGE_REMOVE + 1)) ] && [ '$BADGE_ACTIVE' -eq 0 ]"
check "restore 暂停自动更新并移除后台守护" "grep -q '^AUTO_UPDATE=paused$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state' && grep -q '^DEPLOYED_REV=$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state' && [ '$WATCH_REMOVE_CALLS' -eq $((BEFORE_WATCH_REMOVE + 1)) ]"
check "restore 输出已移除界面标识与暂停自动更新" "grep -q '移除「Workbuddy开启无限N 已开启」界面标识' '$WORK/restore.out' && grep -q '后台自动更新已暂停' '$WORK/restore.out'"

echo "== 先恢复后巡检：暂停期间上游再更新也不自动重装 =="
REMOTE_COMMIT="ffffffffffffffffffffffffffffffffffffffff"
BEFORE_DL=$DOWNLOAD_CALLS
BEFORE_APPLY=$BADGE_APPLY_CALLS
ddy_watch_tick "$(id -un)" "$HOME" "$HOME/.local/state/fuwuqi/ddy-infinite-n" "$HOME/.local/share/fuwuqi/ddy-infinite-n" 0 > "$WORK/tick-paused.out" 2>&1
TICK_PAUSED_RC=$?
check "restored/paused 后后台巡检直接跳过" "[ '$TICK_PAUSED_RC' -eq 0 ] && [ '$DOWNLOAD_CALLS' -eq '$BEFORE_DL' ] && [ '$BADGE_APPLY_CALLS' -eq '$BEFORE_APPLY' ] && [ '$BADGE_ACTIVE' -eq 0 ] && ! grep -q '自动部署' '$WORK/tick-paused.out'"

echo "== 强制重装与状态/检查/日志命令 =="
REMOTE_COMMIT="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
BEFORE_DL=$DOWNLOAD_CALLS
manage_ddy_infinite_n --force --no-restart > "$WORK/force.out" 2>&1
FORCE_RC=$?
check "--force 即使同提交也重下载并全自动运行" "[ '$FORCE_RC' -eq 0 ] && [ '$DOWNLOAD_CALLS' -eq $((BEFORE_DL + 1)) ]"
check "强制重装日志提示" "grep -q '强制重装 Workbuddy开启无限N 补丁器最新版' '$WORK/force.out'"
check "重新全自动运行会恢复界面标识、后台守护与自动更新状态" "[ '$BADGE_ACTIVE' -eq 1 ] && grep -q '^AUTO_UPDATE=active$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state' && grep -q '^DEPLOYED_REV=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
unset DDY_INFINITE_NO_RESTART 2>/dev/null || true
manage_ddy_infinite_n --check > "$WORK/check.out" 2>&1
check "--check 报告已是最新" "[ $? -eq 0 ] && grep -q '补丁器已是最新版本' '$WORK/check.out'"
manage_ddy_infinite_n --status > "$WORK/status.out" 2>&1
check "--status 显示上游/本机/上次结果" "[ $? -eq 0 ] && grep -q 'uernamezzj/WorkBuddy-Prompt-Patcher@main' '$WORK/status.out' && grep -q '本机补丁器：v9.9' '$WORK/status.out' && grep -q '上次结果：deployed' '$WORK/status.out'"
manage_ddy_infinite_n --logs > "$WORK/logs.out" 2>&1
check "--logs 输出最近运行日志尾部" "[ $? -eq 0 ] && grep -q 'fixture deployed' '$WORK/logs.out'"
manage_ddy_infinite_n --update > "$WORK/update.out" 2>&1
check "--update 仅更新源码不改状态" "[ $? -eq 0 ] && grep -q '已是最新版本' '$WORK/update.out' && grep -q '^LAST_RESULT=deployed$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"

echo "== 后台自动巡检：新提交在 WorkBuddy 未运行时自动部署（不主动启动） =="
RUNNING=0
unset DDY_INFINITE_NO_RESTART DDY_INFINITE_WATCH_TICK 2>/dev/null || true
REMOTE_VER="v9.9"
REMOTE_COMMIT="cccccccccccccccccccccccccccccccccccccccc"
BEFORE_DL=$DOWNLOAD_CALLS
BEFORE_APPLY=$BADGE_APPLY_CALLS
BEFORE_LAUNCH=$LAUNCH_CALLS
ddy_watch_tick "$(id -un)" "$HOME" "$HOME/.local/state/fuwuqi/ddy-infinite-n" "$HOME/.local/share/fuwuqi/ddy-infinite-n" 0 > "$WORK/tick-new.out" 2>&1
TICK_NEW_RC=$?
check "巡检发现新提交并下载、返回成功" "[ '$TICK_NEW_RC' -eq 0 ] && [ '$DOWNLOAD_CALLS' -eq $((BEFORE_DL + 1)) ]"
check "巡检自动部署并推进 DEPLOYED_REV 到 cccc…" "grep -q '^LAST_RESULT=deployed$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state' && grep -q '^DEPLOYED_REV=cccccccccccccccccccccccccccccccccccccccc$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "巡检刷新界面徽标但不主动启动 WorkBuddy" "[ '$BADGE_APPLY_CALLS' -eq $((BEFORE_APPLY + 1)) ] && [ '$BADGE_ACTIVE' -eq 1 ] && [ '$LAUNCH_CALLS' -eq '$BEFORE_LAUNCH' ]"
check "巡检输出说明是上游自动更新触发" "grep -q '自动更新' '$WORK/tick-new.out' && grep -q '正在自动部署' '$WORK/tick-new.out'"
check "巡检退出后不污染调用方的 NO_RESTART 环境" "[ -z \"\${DDY_INFINITE_NO_RESTART+x}\" ]"

echo "== 上游更新但 WorkBuddy 正在运行：只缓存源码，等关闭后再自动部署 =="
RUNNING=1
REMOTE_COMMIT="dddddddddddddddddddddddddddddddddddddddd"
BEFORE_DL=$DOWNLOAD_CALLS
BEFORE_APPLY=$BADGE_APPLY_CALLS
BEFORE_CLOSE=$CLOSE_CALLS
BEFORE_LAUNCH=$LAUNCH_CALLS
ddy_watch_tick "$(id -un)" "$HOME" "$HOME/.local/state/fuwuqi/ddy-infinite-n" "$HOME/.local/share/fuwuqi/ddy-infinite-n" 0 > "$WORK/tick-pending.out" 2>&1
TICK_PENDING_RC=$?
check "运行中巡检仍把新源码拉进缓存（不丢更新）" "[ '$TICK_PENDING_RC' -eq 0 ] && [ '$DOWNLOAD_CALLS' -eq $((BEFORE_DL + 1)) ] && grep -q '^UPSTREAM_COMMIT=dddddddddddddddddddddddddddddddddddddddd$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "运行中不关闭、不重启、不替换徽标、不记为已部署" "[ '$CLOSE_CALLS' -eq '$BEFORE_CLOSE' ] && [ '$LAUNCH_CALLS' -eq '$BEFORE_LAUNCH' ] && [ '$BADGE_APPLY_CALLS' -eq '$BEFORE_APPLY' ] && grep -q '^DEPLOYED_REV=cccccccccccccccccccccccccccccccccccccccc$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "默认巡检在运行中不刷屏" "! grep -q '自动部署' '$WORK/tick-pending.out'"

RUNNING=0
BEFORE_DL=$DOWNLOAD_CALLS
BEFORE_APPLY=$BADGE_APPLY_CALLS
BEFORE_LAUNCH=$LAUNCH_CALLS
ddy_watch_tick "$(id -un)" "$HOME" "$HOME/.local/state/fuwuqi/ddy-infinite-n" "$HOME/.local/share/fuwuqi/ddy-infinite-n" 0 > "$WORK/tick-apply-pending.out" 2>&1
TICK_APPLY_RC=$?
check "WorkBuddy 关闭后的下次巡检应用待处理版本，不重复下载" "[ '$TICK_APPLY_RC' -eq 0 ] && [ '$DOWNLOAD_CALLS' -eq '$BEFORE_DL' ] && grep -q '^DEPLOYED_REV=dddddddddddddddddddddddddddddddddddddddd$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state' && grep -q '^LAST_RESULT=deployed$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "延后部署刷新徽标且仍不主动启动 WorkBuddy" "[ '$BADGE_APPLY_CALLS' -eq $((BEFORE_APPLY + 1)) ] && [ '$BADGE_ACTIVE' -eq 1 ] && [ '$LAUNCH_CALLS' -eq '$BEFORE_LAUNCH' ]"

echo "== 手动打开工具箱的巡检：运行中有新版本时给出待应用提示 =="
RUNNING=1
REMOTE_COMMIT="eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"
BEFORE_DL=$DOWNLOAD_CALLS
BEFORE_APPLY=$BADGE_APPLY_CALLS
ddy_watch_tick "$(id -un)" "$HOME" "$HOME/.local/state/fuwuqi/ddy-infinite-n" "$HOME/.local/share/fuwuqi/ddy-infinite-n" 1 > "$WORK/tick-verbose.out" 2>&1
TICK_VERBOSE_RC=$?
check "verbose 巡检拉取新源码并提示：关闭后自动部署或现在选 15" "[ '$TICK_VERBOSE_RC' -eq 0 ] && [ '$DOWNLOAD_CALLS' -eq $((BEFORE_DL + 1)) ] && grep -q '有更新待应用' '$WORK/tick-verbose.out' && grep -q '关闭 WorkBuddy 后会自动部署' '$WORK/tick-verbose.out'"
check "verbose 提示期间仍不替换徽标、不记作已部署" "[ '$BADGE_APPLY_CALLS' -eq '$BEFORE_APPLY' ] && grep -q '^DEPLOYED_REV=dddddddddddddddddddddddddddddddddddddddd$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state' && grep -q '^UPSTREAM_COMMIT=eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"

echo "== 网络不可用：已有缓存时离线继续；无缓存时明确失败 =="
NET_DOWN=1
manage_ddy_infinite_n --no-restart > "$WORK/offline.out" 2>&1
OFFLINE_RC=$?
NET_DOWN=0
check "离线时使用已有缓存继续注入成功" "[ '$OFFLINE_RC' -eq 0 ] && grep -q '继续使用本机缓存 v9.9' '$WORK/offline.out'"
check "离线注入仍写 deployed" "grep -q '^LAST_RESULT=deployed$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"

TMP_HOME="$WORK/empty-home"
mkdir -p "$TMP_HOME"
HOME="$TMP_HOME" DDY_INFINITE_USER="$(id -un)" NET_DOWN=1 manage_ddy_infinite_n --no-restart > "$WORK/offline-empty.out" 2>&1
EMPTY_RC=$?
NET_DOWN=0
check "无缓存且断网时失败并返回非零" "[ '$EMPTY_RC' -ne 0 ] && [ ! -f '$TMP_HOME/.local/share/fuwuqi/ddy-infinite-n/batch_patch_prompts.py' ]"
check "无缓存断网给出检查上游失败提示" "grep -q '检查上游失败' '$WORK/offline-empty.out'"

echo "== 打开工具箱自动巡检（show_menu 钩子）：无更新不动作，有更新自动部署 =="
unset DDY_INFINITE_NO_RESTART 2>/dev/null || true
RUNNING=0
REMOTE_VER="v9.9"
REMOTE_COMMIT="ffffffffffffffffffffffffffffffffffffffff"
BEFORE_DL=$DOWNLOAD_CALLS
BEFORE_APPLY=$BADGE_APPLY_CALLS
BEFORE_LAUNCH=$LAUNCH_CALLS
ddy_auto_update_if_installed > "$WORK/menu-auto.out" 2>&1
MENU_AUTO_RC=$?
check "show_menu 已接入 ddy 自动更新巡检" "grep -q '^    ddy_auto_update_if_installed || true$' '$SOURCE_FILE'"
check "打开工具箱发现新提交后自动更新并部署" "[ '$MENU_AUTO_RC' -eq 0 ] && [ '$DOWNLOAD_CALLS' -eq $((BEFORE_DL + 1)) ] && grep -q '^DEPLOYED_REV=ffffffffffffffffffffffffffffffffffffffff$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state' && grep -q '^LAST_RESULT=deployed$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "菜单巡检刷新徽标但不主动启动 WorkBuddy" "[ '$BADGE_APPLY_CALLS' -eq $((BEFORE_APPLY + 1)) ] && [ '$BADGE_ACTIVE' -eq 1 ] && [ '$LAUNCH_CALLS' -eq '$BEFORE_LAUNCH' ]"
BEFORE_DL=$DOWNLOAD_CALLS
BEFORE_APPLY=$BADGE_APPLY_CALLS
ddy_auto_update_if_installed > "$WORK/menu-auto-noop.out" 2>&1
check "再次打开工具箱且无更新：不下载、不重复部署" "[ $? -eq 0 ] && [ '$DOWNLOAD_CALLS' -eq '$BEFORE_DL' ] && [ '$BADGE_APPLY_CALLS' -eq '$BEFORE_APPLY' ] && [ ! -s '$WORK/menu-auto-noop.out' ]"

echo "== --no-watcher：用户显式关闭后台守护，仅本次手动流程可用 =="
RUNNING=0
BEFORE_WATCH_REMOVE=$WATCH_REMOVE_CALLS
manage_ddy_infinite_n --no-watcher --no-restart > "$WORK/nowatcher.out" 2>&1
NOWATCH_RC=$?
unset DDY_INFINITE_NO_RESTART DDY_INFINITE_NO_WATCHER 2>/dev/null || true
check "--no-watcher 仍成功部署且写入 AUTO_UPDATE=disabled" "[ '$NOWATCH_RC' -eq 0 ] && grep -q '^AUTO_UPDATE=disabled$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state' && grep -q '^LAST_RESULT=deployed$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "禁用后台守护会移除已安装守护并提示" "[ '$WATCH_REMOVE_CALLS' -eq $((BEFORE_WATCH_REMOVE + 1)) ] && grep -q '不安装后台自动更新守护' '$WORK/nowatcher.out'"
BEFORE_DL=$DOWNLOAD_CALLS
REMOTE_COMMIT="1212121212121212121212121212121212121212"
ddy_watch_tick "$(id -un)" "$HOME" "$HOME/.local/state/fuwuqi/ddy-infinite-n" "$HOME/.local/share/fuwuqi/ddy-infinite-n" 0 > "$WORK/tick-disabled.out" 2>&1
check "disabled 状态巡检不再自动处理新提交" "[ '$DOWNLOAD_CALLS' -eq '$BEFORE_DL' ] && [ ! -s '$WORK/tick-disabled.out' ]"

echo "== 参数 / 卸载 / 未知选项 =="
manage_ddy_infinite_n --definitely-unknown > "$WORK/unknown.out" 2>&1
UNKNOWN_RC=$?
check "未知参数返回 2 并打印用法" "[ '$UNKNOWN_RC' -eq 2 ] && grep -q '^用法：' '$WORK/unknown.out'"
manage_ddy_infinite_n --uninstall --yes > "$WORK/uninstall.out" 2>&1
UNINSTALL_RC=$?
check "卸载先恢复官方原版再移除缓存" "[ '$UNINSTALL_RC' -eq 0 ] && grep -q 'fixture restored' '$WORK/uninstall.out' && [ ! -d '$HOME/.local/share/fuwuqi/ddy-infinite-n' ] && [ ! -d '$HOME/.local/state/fuwuqi/ddy-infinite-n' ]"
check "卸载前执行的是 restore" "tail -n 1 '$DdyArgsLog' | grep -q -- '--restore'"

echo "== 静态检查：新增防护 =="
check "菜单 15 的运行/预演/校验/恢复分支先预检 WorkBuddy" "grep -q '1) if ddy_preflight_workbuddy \"\$home\"; then ddy_action_autorun' '$SOURCE_FILE' && grep -q '2) if ddy_preflight_workbuddy \"\$home\"; then' '$SOURCE_FILE' && grep -q '6) if ddy_preflight_workbuddy \"\$home\"; then' '$SOURCE_FILE'"
check "守护 PID 识别使用 ps -ww 完整命令行" "grep -q 'ps -ww -p \"\$pid\" -o command=' '$SOURCE_FILE'"
check "远端提交取不到时保留已存 UPSTREAM_COMMIT" "grep -q 'effective_commit=\"\${remote_commit:-\$saved_commit}\"' '$SOURCE_FILE'"

echo "== 后台守护 PID 识别：完整命令行避免长路径截断后重复启动 =="
mkdir -p "$WORK/fakebin" "$WORK/pidstate"
cat > "$WORK/fakebin/ps" <<'PSEOF'
#!/bin/bash
printf '%s\n' "$*" >> "$FAKE_PS_LOG"
case "$*" in
  *-ww*) printf '/bin/bash %s\n' "$FAKE_PS_CMD" ;;
  *) printf '/bin/bash /Users/very/long/truncated/sta\n' ;;
esac
PSEOF
chmod +x "$WORK/fakebin/ps"
sleep 30 &
SLEEP_PID=$!
printf '%s\n' "$SLEEP_PID" > "$WORK/pidstate/watch.pid"
OLD_PATH="$PATH"
export PATH="$WORK/fakebin:$PATH"
export FAKE_PS_LOG="$WORK/ps.log" FAKE_PS_CMD="$WORK/pidstate/watch-loop.sh"
check "解析出存活的守护 PID" "[ \"\$(ddy_watch_pid '$WORK/pidstate')\" = '$SLEEP_PID' ]"
check "调用 ps 时带 -ww 获取完整命令行" "grep -q -- '-ww -p $SLEEP_PID -o command=' '$WORK/ps.log'"
check "命令行不匹配时拒绝误认复用的 PID" "! FAKE_PS_CMD='$WORK/other-watch-loop.sh' ddy_watch_pid '$WORK/pidstate' >/dev/null 2>&1"
kill "$SLEEP_PID" 2>/dev/null || true
wait "$SLEEP_PID" 2>/dev/null || true
PATH="$OLD_PATH"
unset FAKE_PS_LOG FAKE_PS_CMD

echo "== 徽标注入失败（ASAR 头部长度变化）时回滚 =="
RB="$WORK/rollback"
RB_ASSETS="$RB/Fake.app/Contents/Resources/app.asar.unpacked/renderer/assets"
mkdir -p "$RB_ASSETS"
python3 - "$RB_ASSETS" <<'PYRB'
import hashlib, json, os, plistlib, struct, sys
assets = sys.argv[1]
runtime = os.path.join(assets, "rolldown-runtime-T.js")
data = b"var rb=1;\n"
open(runtime, "wb").write(data)
digest = hashlib.sha256(data).hexdigest()
header = {"files": {"renderer": {"files": {"assets": {"files": {"rolldown-runtime-T.js": {
    "size": len(data), "unpacked": True,
    "integrity": {"algorithm": "SHA256", "hash": digest, "blockSize": 4194304, "blocks": [digest]}}}}}}}}
raw = json.dumps(header, ensure_ascii=False).encode("utf-8")  # 带空格，注入后紧凑序列化长度必变
res = os.path.dirname(os.path.dirname(os.path.dirname(assets)))
with open(os.path.join(res, "app.asar"), "wb") as fh:
    fh.write(struct.pack("<IIII", 4, len(raw) + 8, len(raw) + 4, len(raw)))
    fh.write(raw)
    fh.write(b"PACKED")
with open(os.path.join(os.path.dirname(res), "Info.plist"), "wb") as fh:
    plistlib.dump({"CFBundleIdentifier": "com.test.fake", "ElectronAsarIntegrity": {
        "Resources/app.asar": {"algorithm": "SHA256", "hash": hashlib.sha256(raw).hexdigest()}}}, fh, fmt=plistlib.FMT_BINARY, sort_keys=False)
PYRB
cp "$RB/Fake.app/Contents/Resources/app.asar" "$RB/asar.orig"
cp "$RB/Fake.app/Contents/Info.plist" "$RB/info.orig"
cp "$RB_ASSETS/rolldown-runtime-T.js" "$RB/runtime.orig"
bash -c 'source "$1"; ddy_prepare_badge_helper "$2"' _ "$SOURCE_FILE" "$RB/state"
python3 "$RB/state/ddy-badge.py" apply "$RB_ASSETS" > "$WORK/rollback.out" 2>&1
RB_RC=$?
check "注入失败返回非零并说明原因" "[ $RB_RC -ne 0 ] && grep -q 'length changed' '$WORK/rollback.out'"
check "失败后 runtime 逐字节回滚" "cmp -s '$RB_ASSETS/rolldown-runtime-T.js' '$RB/runtime.orig'"
check "失败后 app.asar 与 Info.plist 未被半改" "cmp -s '$RB/Fake.app/Contents/Resources/app.asar' '$RB/asar.orig' && cmp -s '$RB/Fake.app/Contents/Info.plist' '$RB/info.orig'"

echo "== 远端提交 SHA 暂时取不到：保留旧提交、不重复下载 =="
STATE_DIR="$HOME/.local/state/fuwuqi/ddy-infinite-n"
INSTALL_DIR="$HOME/.local/share/fuwuqi/ddy-infinite-n"
mkdir -p "$INSTALL_DIR/wb_patcher"
printf 'PATCHER_VERSION = "v9.9"\n' > "$INSTALL_DIR/batch_patch_prompts.py"
: > "$INSTALL_DIR/custom_input.txt"
: > "$INSTALL_DIR/macos_resign.sh"
: > "$INSTALL_DIR/wb_patcher/__init__.py"
OLD_SHA="9999999999999999999999999999999999999999"
ddy_write_state "$STATE_DIR" v9.9 v9.9 "$OLD_SHA" deployed "" "$HOME" "$OLD_SHA" active
BEFORE_DL=$DOWNLOAD_CALLS
( ddy_fetch_remote_commit() { return 1; }; ddy_ensure_source "$STATE_DIR" "$INSTALL_DIR" "$(id -un)" "$HOME" auto > "$WORK/commit-fail-ensure.out" 2>&1 )
ENSURE_RC=$?
check "提交取不到仍识别版本最新且不重复下载" "[ $ENSURE_RC -eq 0 ] && [ '$DOWNLOAD_CALLS' -eq '$BEFORE_DL' ] && grep -q '已是最新版本 v9.9' '$WORK/commit-fail-ensure.out'"
check "状态保留原 UPSTREAM_COMMIT 不被清空" "grep -q '^UPSTREAM_COMMIT=$OLD_SHA$' '$STATE_DIR/state'"

echo "== 客户端已不在：巡检跳过，--uninstall 仍能清掉缓存 =="
BEFORE_DL=$DOWNLOAD_CALLS
REMOTE_COMMIT="abababababababababababababababababababab"
ddy_workbuddy_app_path() { return 1; }
ddy_watch_tick "$(id -un)" "$HOME" "$STATE_DIR" "$INSTALL_DIR" 1 > "$WORK/tick-noapp.out" 2>&1
TICK_NOAPP_RC=$?
check "未安装客户端时巡检直接跳过（不下载、不报错）" "[ $TICK_NOAPP_RC -eq 0 ] && [ '$DOWNLOAD_CALLS' -eq '$BEFORE_DL' ] && [ ! -s '$WORK/tick-noapp.out' ]"
ARGS_BEFORE=$(wc -l < "$DdyArgsLog" | tr -d ' ')
manage_ddy_infinite_n --uninstall --yes > "$WORK/uninstall-noapp.out" 2>&1
UN_NOAPP_RC=$?
ARGS_AFTER=$(wc -l < "$DdyArgsLog" | tr -d ' ')
check "客户端已删除时 --uninstall 仍成功清理缓存与守护" "[ $UN_NOAPP_RC -eq 0 ] && [ ! -d '$INSTALL_DIR' ] && [ ! -d '$STATE_DIR' ] && grep -q '无需还原官方原版' '$WORK/uninstall-noapp.out'"
check "客户端不存在时不再调用上游 restore" "[ '$ARGS_BEFORE' = '$ARGS_AFTER' ]"

echo ""
echo "=============================================="
printf '通过 %d 项，失败 %d 项\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
