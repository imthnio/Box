#!/bin/bash
# ddy无限N 回归测试：不联网、不触碰真实 WorkBuddy，仅用假上游 + 假补丁器验证完整编排。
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
export DDY_INFINITE_USER="$(id -un)"
export DDY_INFINITE_NO_RESTART=0
unset DDY_INFINITE_HOME DDY_INFINITE_STATE DDY_INFINITE_PYTHON DDY_INFINITE_ASSUME_YES 2>/dev/null || true

# shellcheck source=/dev/null
source "$SOURCE_FILE"

echo "== 静态接线与解析 =="
check "菜单包含 15. ddy无限N" "grep -q 'echo \"15\\. ddy无限N\"' '$SOURCE_FILE'"
check "菜单 case 15 直接调用 manage_ddy_infinite_n" "grep -q '^            15) manage_ddy_infinite_n' '$SOURCE_FILE'"
check "命令分发包含 ddy 别名" "grep -q '^        ddy|ddy无限N|' '$SOURCE_FILE'"
check "数组下标切片兼容 bash 3.2（无 mapfile/关联数组）" "! grep -qE 'declare -A|mapfile|readarray' '$SOURCE_FILE'"
check "版本解析失败返回非零" "! ddy_source_version /nonexistent-ddy-dir >/dev/null 2>&1"
mkdir -p "$WORK/ver/wb_patcher"
printf 'PATCHER_VERSION = "v9.9"\n' > "$WORK/ver/wb_patcher/runtime.py"
check "版本解析回退 runtime.py" "[ \"\$(ddy_source_version '$WORK/ver')\" = 'v9.9' ]"
check "当前非 root 用户解析为自身" "[ \"\$(ddy_target_user)\" = \"\$(id -un)\" ]"
check "HOME 被尊重为当前用户家目录" "[ \"\$(ddy_target_home \"\$(id -un)\")\" = '$HOME' ]"

# 隔离预检、进程、重启；真实补丁器源码检查由下方假下载器提供
ddy_preflight_workbuddy() { return 0; }
RUNNING=0
CLOSE_CALLS=0
LAUNCH_CALLS=0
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
    local dest="$1" state_dir="$2" commit="$3" ref="$4" version="$5" user="$6"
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
manage_ddy_infinite_n --dry-run > "$WORK/dry.out" 2>&1
DRY_RC=$?
check "预演返回成功（上游因不落盘返回 1 也能正确识别）" "[ '$DRY_RC' -eq 0 ]"
check "预演未关闭客户端" "[ '$CLOSE_CALLS' -eq '$CLOSE_BEFORE' ]"
check "预演未自动重启" "[ '$LAUNCH_CALLS' -eq '$LAUNCH_BEFORE' ]"
check "预演调用带 --dry-run 且无 --require-closed" "tail -n 1 '$DdyArgsLog' | grep -q -- '--auto --dry-run --verbose' && ! tail -n 1 '$DdyArgsLog' | grep -q -- '--require-closed'"
check "预演状态为 dry-run" "grep -q '^LAST_RESULT=dry-run$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "预演输出摘要说明待处理轨道" "grep -q '待处理轨道：R1, R2' '$WORK/dry.out'"
check "预演日志已生成" "[ -s '$HOME/.local/state/fuwuqi/ddy-infinite-n/dry-run.log' ]"

echo "== 失败路径：返回非零、记录 failed；--no-restart 时不自动启动 =="
RUNNING=1
export DdyFakeFail=1
manage_ddy_infinite_n --no-restart > "$WORK/fail.out" 2>&1
FAIL_RC=$?
unset DdyFakeFail
check "注入失败返回非零" "[ '$FAIL_RC' -ne 0 ]"
check "状态写入 failed" "grep -q '^LAST_RESULT=failed$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
check "--no-restart 即使失败也不自动重启" "[ '$RUNNING' -eq 0 ] && [ '$LAUNCH_CALLS' -eq '$LAUNCH_BEFORE' ]"
check "失败输出给出日志与还原提示" "grep -q 'fuwuqi ddy --restore' '$WORK/fail.out'"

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
manage_ddy_infinite_n --restore > "$WORK/restore.out" 2>&1
RES_RC=$?
check "restore 成功" "[ '$RES_RC' -eq 0 ]"
check "restore 调用只带 --restore --verbose" "tail -n 1 '$DdyArgsLog' | grep -q -- '--restore --verbose' && ! tail -n 1 '$DdyArgsLog' | grep -q -- '--auto'"
check "restore 自动关闭并重启" "[ '$CLOSE_CALLS' -eq $((BEFORE_CLOSE + 1)) ] && [ '$LAUNCH_CALLS' -eq $((BEFORE_LAUNCH + 1)) ]"
check "restore 状态为 restored 且清空旧报告路径" "grep -q '^LAST_RESULT=restored$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state' && grep -q '^REPORT_PATH=$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"

echo "== 强制重装与状态/检查/日志命令 =="
BEFORE_DL=$DOWNLOAD_CALLS
manage_ddy_infinite_n --force --no-restart > "$WORK/force.out" 2>&1
FORCE_RC=$?
check "--force 即使同提交也重下载并全自动运行" "[ '$FORCE_RC' -eq 0 ] && [ '$DOWNLOAD_CALLS' -eq $((BEFORE_DL + 1)) ]"
check "强制重装日志提示" "grep -q '强制重装 ddy无限N 补丁器最新版' '$WORK/force.out'"
manage_ddy_infinite_n --check > "$WORK/check.out" 2>&1
check "--check 报告已是最新" "[ $? -eq 0 ] && grep -q '补丁器已是最新版本' '$WORK/check.out'"
manage_ddy_infinite_n --status > "$WORK/status.out" 2>&1
check "--status 显示上游/本机/上次结果" "[ $? -eq 0 ] && grep -q 'uernamezzj/WorkBuddy-Prompt-Patcher@main' '$WORK/status.out' && grep -q '本机补丁器：v9.9' '$WORK/status.out' && grep -q '上次结果：deployed' '$WORK/status.out'"
manage_ddy_infinite_n --logs > "$WORK/logs.out" 2>&1
check "--logs 输出最近运行日志尾部" "[ $? -eq 0 ] && grep -q 'fixture deployed' '$WORK/logs.out'"
manage_ddy_infinite_n --update > "$WORK/update.out" 2>&1
check "--update 仅更新源码不改状态" "[ $? -eq 0 ] && grep -q '已是最新版本' '$WORK/update.out' && grep -q '^LAST_RESULT=deployed$' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"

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

echo "== 参数 / 卸载 / 未知选项 =="
manage_ddy_infinite_n --definitely-unknown > "$WORK/unknown.out" 2>&1
UNKNOWN_RC=$?
check "未知参数返回 2 并打印用法" "[ '$UNKNOWN_RC' -eq 2 ] && grep -q '^用法：' '$WORK/unknown.out'"
manage_ddy_infinite_n --uninstall --yes > "$WORK/uninstall.out" 2>&1
UNINSTALL_RC=$?
check "卸载先恢复官方原版再移除缓存" "[ '$UNINSTALL_RC' -eq 0 ] && grep -q 'fixture restored' '$WORK/uninstall.out' && [ ! -d '$HOME/.local/share/fuwuqi/ddy-infinite-n' ] && [ ! -d '$HOME/.local/state/fuwuqi/ddy-infinite-n' ]"
check "卸载前执行的是 restore" "tail -n 1 '$DdyArgsLog' | grep -q -- '--restore'"

echo ""
echo "=============================================="
printf '通过 %d 项，失败 %d 项\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
