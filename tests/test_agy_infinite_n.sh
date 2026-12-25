#!/bin/bash
# 反重力无限N（菜单 18）回归测试：隔离 HOME，不联网、不触碰真实 agy / 代理 / 后台项。
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE_FILE="$ROOT/install.sh"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/agy-inf-tests.XXXXXX")" || exit 1
WORK="$(cd "$WORK" && pwd -P)" || exit 1
trap '[ "${KEEP_TESTS:-0}" = "1" ] && echo "KEEP_WORK=$WORK" || rm -rf "$WORK"' EXIT

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf '  \033[32mPASS\033[0m %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf '  \033[31mFAIL\033[0m %s\n' "$1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1${3:+ -- $3}"; fi; }

bash -n "$SOURCE_FILE" || { echo "install.sh syntax error"; exit 1; }

export HOME="$WORK/home"
mkdir -p "$HOME"
AGY_INFINITE_USER="$(id -un)" || exit 1
export AGY_INFINITE_USER
export AGY_INFINITE_MIN_AGY_BYTES=16
unset AGY_INFINITE_REPO AGY_INFINITE_REF AGY_INFINITE_HOME AGY_INFINITE_STATE AGY_INFINITE_NODE AGY_INFINITE_NO_AUTO_UPDATE 2>/dev/null || true

# shellcheck source=/dev/null
source "$SOURCE_FILE"

echo "== 静态接线与参数 =="
check "菜单包含 18. 反重力无限N" "grep -q 'echo \"18\\. 反重力无限N\"' '$SOURCE_FILE'"
check "菜单 case 18 调用 manage_agy_infinite_n" "grep -q '^            18) manage_agy_infinite_n' '$SOURCE_FILE'"
check "菜单输入提示和范围已更新到 19" "grep -q '请选择 \\[0-19\\]' '$SOURCE_FILE' && grep -q '请输入 0~19 的数字' '$SOURCE_FILE'"
check "命令分发包含 agy-n 与中文别名" "grep -q '^        agy-n|agy-inf|agy-infinite|antigravity-infinite|antigravity-infinite-n|反重力无限N)' '$SOURCE_FILE'"
check "打开工具箱菜单会巡检本功能" "grep -q '^    agy_inf_auto_update_if_installed || true$' '$SOURCE_FILE'"
awk '/^# ==================== 18\. 反重力无限N/{f=1} f{print} /^show_menu\(\) \{/{exit}' "$SOURCE_FILE" > "$WORK/section18.sh"
check "本功能区不注册 launchd / LaunchAgent / KeepAlive" "! grep -q 'launchctl bootstrap\|launchctl bootout\|<key>KeepAlive</key>\|<key>RunAtLoad</key>' '$WORK/section18.sh'"
check "符合 bash 3.2（无关联数组/mapfile/readarray）" "! grep -qE 'declare -A|mapfile|readarray' '$SOURCE_FILE'"

manage_agy_infinite_n --help > "$WORK/help.out" 2>&1
check "--help 返回 0 并显示用法" "[ $? -eq 0 ] && grep -q '反重力无限N ——' '$WORK/help.out' && grep -q 'fuwuqi agy-n --force' '$WORK/help.out'"
manage_agy_infinite_n --definitely-unknown > "$WORK/unknown.out" 2>&1
check "未知参数返回 2" "[ $? -eq 2 ] && grep -q '未知参数' '$WORK/unknown.out'"

# 模拟父进程为 root、子进程为目标用户。管道内必须能加载原脚本且只执行指定动作。
(
    target="$(id -un)"
    id() { if [ "$1" = "-un" ]; then echo simulated-parent; else command id "$@"; fi; }
    agy_inf_as_user() { shift 2; "$@"; }
    agy_inf_dispatch status "$target" "$HOME"
) > "$WORK/dispatch.out" 2>&1
check "跨用户子进程接收脚本并按指定 HOME 查询" "[ $? -eq 0 ] && grep -Fq '$HOME/.local/share/agarmor/kit' '$WORK/dispatch.out'"

echo "== 版本解析与状态文件 =="
FIX="$WORK/fixture"
mkdir -p "$FIX/src/layers" "$FIX/src/host" "$FIX/bin" "$FIX/src/util" "$FIX/profiles/hosts/2.42.0"
printf '{\n  "name": "agarmor",\n  "version": "3.9.9"\n}\n' > "$FIX/package.json"
cat > "$FIX/agarmor.config.json" <<'EOF'
{
  "divert": {"port": 50100, "mode": "inject", "frame": "home", "brandInSystem": false},
  "banner": {"enabled": true},
  "badge": {"enabled": true}
}
EOF
printf '#!/usr/bin/env node\nconsole.log("fixture")\n' > "$FIX/bin/agarmor.mjs"
printf 'export const x = 1\n' > "$FIX/src/util/paths.mjs"
printf '{}\n' > "$FIX/profiles/hosts/2.42.0/profile.json"
cat > "$FIX/src/layers/cli.mjs" <<'EOF'
const x = 1
export function cliTargets() {
  const cands = [
    join(HOME, '.local', 'bin', 'agy.real'),
    join(HOME, '.gemini', 'bin', 'agy'),
    join(HOME, '.gemini', 'bin', 'agy.real'),
  ]
  return cands
}
EOF
cat > "$FIX/src/host/profile.mjs" <<'EOF'
function cmpVer(a, b) { return 0 }
export function loadProfile(cfg, version = null, { autoAdapt = false, saveAdapted = true } = {}) {
  const v = version || hostVersion(cfg.hostRoot)
  if (!v) return { ok: false, error: 'host-version-unknown' }
  const p = profilePath(cfg, v)
  return { ok: true, version: v, profile: {} }
}
EOF
check "从 package.json 解析上游版本" "[ \"\$(agy_inf_source_version '$FIX')\" = '3.9.9' ]"
check "不存在的源码目录返回非零" "! agy_inf_source_version '$WORK/nope' >/dev/null 2>&1"
check "完整夹具通过源码结构校验" "agy_inf_source_valid '$FIX'"
rm -f "$FIX/src/layers/cli.mjs"
check "缺关键文件时源码校验失败" "! agy_inf_source_valid '$FIX'"
check "状态目录随 HOME 隔离" "[ \"\$(agy_inf_state_dir '$HOME')\" = '$HOME/.local/state/agarmor-infinite-n' ]"
check "运行根目录默认 ~/.local/share/agarmor" "[ \"\$(agy_inf_root '$HOME')\" = '$HOME/.local/share/agarmor' ]"

ag_inf_commit_a="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
ag_inf_commit_b="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
ag_inf_commit_c="cccccccccccccccccccccccccccccccccccccccc"
ag_inf_commit_d="dddddddddddddddddddddddddddddddddddddddd"
ag_inf_commit_e="eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"
ag_inf_commit_f="ffffffffffffffffffffffffffffffffffffffff"
mkdir -p "$HOME/.local/bin"
check "没有真实 CLI 时禁止写入已部署状态" "! agy_inf_write_state '$HOME' 3.9.9 3.9.9 '$ag_inf_commit_a' deployed"
cp "$FIX/package.json" "$HOME/.local/bin/agy.real"
agy_inf_write_state "$HOME" "3.9.9" "3.9.9" "$ag_inf_commit_a" "deployed"
STATE_FILE="$(agy_inf_state_dir "$HOME")/state"
check "状态记录已部署版本与提交" "grep -q '^INSTALLED_VERSION=3.9.9$' '$STATE_FILE' && grep -q '^DEPLOYED_COMMIT=$ag_inf_commit_a$' '$STATE_FILE' && grep -q '^LAST_RESULT=deployed$' '$STATE_FILE'"
agy_inf_write_state "$HOME" "3.9.9" "3.9.9" "$ag_inf_commit_b" "failed"
check "失败状态记录 failed 但不覆盖上次成功部署提交" "grep -q '^LAST_RESULT=failed$' '$STATE_FILE' && grep -q '^DEPLOYED_COMMIT=$ag_inf_commit_a$' '$STATE_FILE' && grep -q '^UPSTREAM_COMMIT=$ag_inf_commit_b$' '$STATE_FILE'"
agy_inf_write_state "$HOME" "3.9.9" "3.9.9" "$ag_inf_commit_a" "deployed"

rm -f "$HOME/.local/bin/agy.real"

echo "== CLI-only 兼容补丁（真实 Python，隔离夹具） =="
# 恢复缺失的 cli.mjs 供后续补丁与编排使用
cat > "$FIX/src/layers/cli.mjs" <<'EOF'
const x = 1
export function cliTargets() {
  const cands = [
    join(HOME, '.local', 'bin', 'agy.real'),
    join(HOME, '.gemini', 'bin', 'agy'),
    join(HOME, '.gemini', 'bin', 'agy.real'),
  ]
  return cands
}
EOF
cp -R "$FIX" "$WORK/patch-fixture"
agy_inf_patch_source "$WORK/patch-fixture" python3 > "$WORK/patch.out" 2>&1
check "补丁成功返回 0" "[ $? -eq 0 ]"
check "cliTargets 增加直接 ~/.local/bin/agy 候选" "grep -q \"join(HOME, '.local', 'bin', 'agy'),\" '$WORK/patch-fixture/src/layers/cli.mjs'"
check "loadProfile 增加无宿主时回退最新画像" "grep -q 'CLI-only 安装' '$WORK/patch-fixture/src/host/profile.mjs' && grep -q 'cmpVer(b, a)' '$WORK/patch-fixture/src/host/profile.mjs' && grep -q 'if (newest) v = newest' '$WORK/patch-fixture/src/host/profile.mjs'"
SUM1="$(shasum "$WORK/patch-fixture/src/layers/cli.mjs" "$WORK/patch-fixture/src/host/profile.mjs" | awk '{print $1}' | tr '\n' ' ')"
agy_inf_patch_source "$WORK/patch-fixture" python3 >/dev/null 2>&1
SUM2="$(shasum "$WORK/patch-fixture/src/layers/cli.mjs" "$WORK/patch-fixture/src/host/profile.mjs" | awk '{print $1}' | tr '\n' ' ')"
check "重复打补丁幂等（文件哈希不变）" "[ '$SUM1' = '$SUM2' ]"
check "哨兵只出现一次" "[ \"\$(grep -c \"join(HOME, '.local', 'bin', 'agy'),\" '$WORK/patch-fixture/src/layers/cli.mjs')\" = 1 ] && [ \"\$(grep -c 'CLI-only 安装' '$WORK/patch-fixture/src/host/profile.mjs')\" = 1 ]"
cp -R "$FIX" "$WORK/bad-fixture"
python3 - "$WORK/bad-fixture/src/host/profile.mjs" <<'PYBAD'
from pathlib import Path
import sys
p = Path(sys.argv[1]); p.write_text(p.read_text().replace("const v = version || hostVersion(cfg.hostRoot)", "const v = version || somethingElse()"))
PYBAD
agy_inf_patch_source "$WORK/bad-fixture" python3 > "$WORK/bad.out" 2>&1
check "上游结构变化时补丁明确失败（不静默错改）" "[ $? -ne 0 ] && grep -q 'compat-patch:' '$WORK/bad.out'"

# 上游 v3.6+：cliTargets 改为 names/dirs 循环（已内置 'agy' 候选），只补 loadProfile，不重复插入
V36="$WORK/v36-fixture"
cp -R "$FIX" "$V36"
cat > "$V36/src/layers/cli.mjs" <<'EOF'
export function cliTargets() {
  const names = IS_WIN ? ['agy.real.exe', 'agy.exe', 'agy.real', 'agy'] : ['agy.real', 'agy']
  const dirs = [join(HOME, '.local', 'bin'), join(HOME, '.gemini', 'bin')]
  const cands = []
  for (const d of dirs) for (const n of names) cands.push(join(d, n))
  return cands
}
EOF
V36_CLI_SUM="$(shasum "$V36/src/layers/cli.mjs" | awk '{print $1}')"
agy_inf_patch_source "$V36" python3 > "$WORK/v36.out" 2>&1
check "上游 v3.6+ names/dirs 布局补丁成功" "[ $? -eq 0 ]"
check "上游 v3.6+ 已内置 agy 候选：不改 cli.mjs、不重复插入" "[ \"\$(shasum '$V36/src/layers/cli.mjs' | awk '{print \$1}')\" = '$V36_CLI_SUM' ] && ! grep -q \"join(HOME, '.local', 'bin', 'agy'),\" '$V36/src/layers/cli.mjs'"
check "上游 v3.6+ 仍补齐 loadProfile 回退" "grep -q 'CLI-only 安装' '$V36/src/host/profile.mjs' && grep -q 'if (newest) v = newest' '$V36/src/host/profile.mjs'"
agy_inf_patch_source "$V36" python3 >/dev/null 2>&1
check "上游 v3.6+ 重复打补丁幂等" "[ \"\$(grep -c 'CLI-only 安装' '$V36/src/host/profile.mjs')\" = 1 ] && [ \"\$(shasum '$V36/src/layers/cli.mjs' | awk '{print \$1}')\" = '$V36_CLI_SUM' ]"
BADCLI="$WORK/badcli-fixture"
cp -R "$FIX" "$BADCLI"
printf 'export function cliTargets() { return [] }\n' > "$BADCLI/src/layers/cli.mjs"
agy_inf_patch_source "$BADCLI" python3 > "$WORK/badcli.out" 2>&1
check "cliTargets 结构变化时补丁明确失败" "[ $? -ne 0 ] && grep -q 'compat-patch: upstream cliTargets layout changed' '$WORK/badcli.out'"

echo "== 已装甲但原件库缺失：沿用现有装甲继续部署 =="
if command -v node >/dev/null 2>&1; then
    NO_ORIG_NODE="$(command -v node)"
    check "仅缺原件库的 verify JSON 被识别" "agy_inf_verify_only_missing_original '$NO_ORIG_NODE' '{\"layers\":{\"cli\":{\"clean\":false,\"rows\":[{\"clean\":true,\"armored\":true,\"hasOrig\":false}],\"env\":{\"pending\":0}}}}'"
    check "有原件时不算缺原件" "! agy_inf_verify_only_missing_original '$NO_ORIG_NODE' '{\"layers\":{\"cli\":{\"clean\":true,\"rows\":[{\"clean\":true,\"armored\":true,\"hasOrig\":true}],\"env\":{\"pending\":0}}}}'"
    check "装甲不干净时不放过" "! agy_inf_verify_only_missing_original '$NO_ORIG_NODE' '{\"layers\":{\"cli\":{\"clean\":false,\"rows\":[{\"clean\":false,\"armored\":true,\"hasOrig\":false}],\"env\":{\"pending\":0}}}}'"
    check "env 未对齐时不放过" "! agy_inf_verify_only_missing_original '$NO_ORIG_NODE' '{\"layers\":{\"cli\":{\"clean\":false,\"rows\":[{\"clean\":true,\"armored\":true,\"hasOrig\":false}],\"env\":{\"pending\":1}}}}'"
    check "非 JSON 输出不放过" "! agy_inf_verify_only_missing_original '$NO_ORIG_NODE' 'cli(agy): DIRTY'"
    NO_ORIG_KIT="$WORK/no-orig-kit"
    mkdir -p "$NO_ORIG_KIT/bin"
    cat > "$NO_ORIG_KIT/bin/agarmor.mjs" <<'EOF'
const args = process.argv.slice(2)
const mode = process.env.NO_ORIG_MODE || 'missing'
if (args[0] === 'install') {
  if (mode === 'ok') { console.log('OK    全部已对齐'); process.exit(0) }
  console.log('WARN  cli: /x/agy.real 已装甲但原件库缺原件，跳过（先回滚或补原件）')
  process.exit(3)
}
if (args.includes('--json')) {
  const rows = mode === 'dirty'
    ? [{ file: '/x/agy.real', clean: false, armored: true, hasOrig: false, reasons: ['residual:x'] }]
    : [{ file: '/x/agy.real', clean: true, armored: true, hasOrig: false, reasons: [] }]
  console.log(JSON.stringify({ version: '2.42.0', layers: { cli: { clean: false, targets: 1, rows, env: { pending: 0, notes: [] } } } }))
  process.exit(3)
}
if (mode === 'ok') { console.log('cli(agy): clean  目标=1  已装甲=1  env=ok'); process.exit(0) }
console.log('cli(agy): DIRTY  目标=1  已装甲=1  env=ok')
process.exit(3)
EOF
    NO_ORIG_HOME="$WORK/no-orig-home"
    mkdir -p "$NO_ORIG_HOME/.local/bin"
    NO_ORIG_LOG="$WORK/no-orig.log"; : > "$NO_ORIG_LOG"
    NO_ORIG_MODE=missing agy_inf_install_verify "$NO_ORIG_HOME" "$(id -un)" "$NO_ORIG_NODE" "$NO_ORIG_KIT" "$NO_ORIG_LOG" > "$WORK/no-orig.out" 2>&1
    check "已装甲仅缺原件：视为部署成功并提示" "[ $? -eq 0 ] && grep -q '沿用现有装甲继续部署' '$WORK/no-orig.out' && grep -q '已装甲但原件库缺原件' '$NO_ORIG_LOG' && grep -q 'hasOrig' '$NO_ORIG_LOG'"
    NO_ORIG_MODE=dirty agy_inf_install_verify "$NO_ORIG_HOME" "$(id -un)" "$NO_ORIG_NODE" "$NO_ORIG_KIT" "$NO_ORIG_LOG" > "$WORK/no-orig-dirty.out" 2>&1
    check "已装甲但不干净：仍然失败，不误判" "[ $? -ne 0 ] && ! grep -q '沿用现有装甲继续部署' '$WORK/no-orig-dirty.out'"
    NO_ORIG_MODE=ok agy_inf_install_verify "$NO_ORIG_HOME" "$(id -un)" "$NO_ORIG_NODE" "$NO_ORIG_KIT" "$NO_ORIG_LOG" > "$WORK/no-orig-ok.out" 2>&1
    check "正常 install + verify 路径不受影响" "[ $? -eq 0 ] && ! grep -q '沿用现有装甲继续部署' '$WORK/no-orig-ok.out'"
else
    echo "  SKIP 未找到 node，跳过 verify JSON 判定测试"
fi

echo "== wrapper / 原始备份布局 =="
FRESH="$WORK/fresh-layout"
mkdir -p "$FRESH/.local/bin"
printf '#!/bin/sh\necho fake-agy-original "$@"\n# padding padding padding\n' > "$FRESH/.local/bin/agy"
chmod 755 "$FRESH/.local/bin/agy"
ORIG_SUM="$(shasum "$FRESH/.local/bin/agy" | awk '{print $1}')"
agy_inf_ensure_layout "$FRESH" "$(id -un)" > "$WORK/layout.out" 2>&1
check "直装 agy 被改名为 agy.real 并保留原件备份" "[ -f '$FRESH/.local/bin/agy.real' ] && [ -f '$FRESH/agy.original.bak' ] && [ \"\$(shasum '$FRESH/agy.original.bak' | awk '{print \$1}')\" = '$ORIG_SUM' ] && [ \"\$(shasum '$FRESH/.local/bin/agy.real' | awk '{print \$1}')\" = '$ORIG_SUM' ]"
check "家目录下的 .local/bin/agy 变为可执行薄 wrapper" "[ -x '$FRESH/.local/bin/agy' ] && grep -q '^#!/bin/sh$' '$FRESH/.local/bin/agy' && grep -q 'agarmor agy wrapper' '$FRESH/.local/bin/agy' && grep -q 'AGY_CLI_DISABLE_AUTO_UPDATE=1' '$FRESH/.local/bin/agy' && grep -q 'AGY_INFINITE_N_ACTIVE=1' '$FRESH/.local/bin/agy' && grep -q 'divert start' '$FRESH/.local/bin/agy' && grep -q 'exec \"\$HOME/.local/bin/agy.real\" \"\$@\"' '$FRESH/.local/bin/agy'"
check "wrapper 不经过 bash，不注册 launchd" "! grep -q '/bin/bash\|launchctl\|KeepAlive' '$FRESH/.local/bin/agy'"
HOME="$FRESH" "$FRESH/.local/bin/agy" --version > "$WORK/wrap-run.out" 2>&1
check "wrapper 正确转发到 agy.real" "grep -q '^fake-agy-original --version$' '$WORK/wrap-run.out'"
WRAP_SUM1="$(shasum "$FRESH/.local/bin/agy" | awk '{print $1}')"
agy_inf_ensure_layout "$FRESH" "$(id -un)" >/dev/null 2>&1
WRAP_SUM2="$(shasum "$FRESH/.local/bin/agy" | awk '{print $1}')"
check "重复 ensure_layout 幂等且不覆盖原件备份" "[ '$WRAP_SUM1' = '$WRAP_SUM2' ] && [ \"\$(shasum '$FRESH/agy.original.bak' | awk '{print \$1}')\" = '$ORIG_SUM' ]"
BADHOME="$WORK/no-agy-home"; mkdir -p "$BADHOME"
agy_inf_ensure_layout "$BADHOME" "$(id -un)" > "$WORK/noagy.out" 2>&1
check "未安装 agy 时明确失败" "[ $? -ne 0 ] && grep -q '未找到 agy' '$WORK/noagy.out'"

echo "== 主流程编排：首次安装 / 无更新 / 钩子自动更新 / 新提交 / 新版本 =="
mkdir -p "$HOME/.local/bin"
printf '#!/bin/sh\necho fake-main-agy "$@"\n# padding padding padding\n' > "$HOME/.local/bin/agy"
chmod 755 "$HOME/.local/bin/agy"
UPSTREAM_VER="3.9.9"
UPSTREAM_COMMIT="$ag_inf_commit_a"
UPSTREAM_KIT="$WORK/upstream-v1"
cp -R "$FIX" "$UPSTREAM_KIT"
SNAP_CALLS=0; INSTALL_CALLS=0; STOP_CALLS=0; START_CALLS=0
FAIL_FETCH=0; FAIL_INSTALL=0; FAIL_START=0; FAIL_SNAP=0
agy_inf_prepare_node() { printf '/usr/bin/true\n'; }
agy_inf_fetch_remote_version() { [ "$FAIL_FETCH" = "1" ] && return 1; printf '%s\n' "$UPSTREAM_VER"; }
agy_inf_fetch_remote_commit() { [ "$FAIL_FETCH" = "1" ] && return 1; printf '%s\n' "$UPSTREAM_COMMIT"; }
agy_inf_fetch_snapshot() {
    local dest="$1"
    SNAP_CALLS=$((SNAP_CALLS + 1))
    [ "$FAIL_SNAP" = "1" ] && return 1
    cp -R "$UPSTREAM_KIT" "$dest"
}
agy_inf_install_verify() {
    INSTALL_CALLS=$((INSTALL_CALLS + 1))
    [ "$FAIL_INSTALL" = "1" ] && { printf 'damaged' > "$1/.local/bin/agy.real"; printf 'fixture install failure\n' >> "$5"; return 1; }
    return 0
}
agy_inf_stop_proxy() { STOP_CALLS=$((STOP_CALLS + 1)); return 0; }
agy_inf_start_proxy() { START_CALLS=$((START_CALLS + 1)); [ "$FAIL_START" = "1" ] && return 1; return 0; }

KIT="$HOME/.local/share/agarmor/kit"
SSTATE="$(agy_inf_state_dir "$HOME")/state"
manage_agy_infinite_n > "$WORK/first.out" 2>&1
FIRST_RC=$?
check "首次选择菜单 18 自动安装成功" "[ '$FIRST_RC' -eq 0 ]" "rc=$FIRST_RC"
check "首次下载快照并调用安装校验各一次" "[ '$SNAP_CALLS' -eq 1 ] && [ '$INSTALL_CALLS' -eq 1 ] && [ '$START_CALLS' -eq 1 ]"
check "运行目录来自上游快照且版本正确" "[ -f '$KIT/.box-source' ] && grep -q '^SOURCE_VERSION=3.9.9$' '$KIT/.box-source' && grep -q '^SOURCE_COMMIT=$ag_inf_commit_a$' '$KIT/.box-source'"
check "部署后的源码已带 CLI-only 补丁" "grep -q \"join(HOME, '.local', 'bin', 'agy'),\" '$KIT/src/layers/cli.mjs' && grep -q 'CLI-only 安装' '$KIT/src/host/profile.mjs'"
check "部署后的配置已关闭品牌开场白并改用中性帧" "python3 - '$KIT/agarmor.config.json' <<'PYCFG'
import json, sys
c = json.load(open(sys.argv[1]))
assert c['banner']['enabled'] is False, c.get('banner')
assert c['divert']['frame'] == 'neutral', c.get('divert', {}).get('frame')
assert c['divert']['brandInSystem'] is False, c.get('divert', {}).get('brandInSystem')
PYCFG"
check "状态写入 deployed 与已部署提交" "grep -q '^LAST_RESULT=deployed$' '$SSTATE' && grep -q '^INSTALLED_VERSION=3.9.9$' '$SSTATE' && grep -q '^DEPLOYED_COMMIT=$ag_inf_commit_a$' '$SSTATE'"
check "状态记录 agy.real 大小与 mtime 指纹" "[ \"\$(grep '^AGY_REAL_SIZE=' '$SSTATE' | cut -d= -f2)\" = \"\$(stat -f %z '$HOME/.local/bin/agy.real' 2>/dev/null || stat -c %s '$HOME/.local/bin/agy.real')\" ] && [ \"\$(grep '^AGY_REAL_MTIME=' '$SSTATE' | cut -d= -f2)\" = \"\$(stat -f %m '$HOME/.local/bin/agy.real' 2>/dev/null || stat -c %Y '$HOME/.local/bin/agy.real')\" ]"
check "输出首次安装与就绪提示" "grep -q '首次安装 反重力无限N v3.9.9' '$WORK/first.out' && grep -q '反重力无限N 已就绪：v3.9.9' '$WORK/first.out' && grep -q '不注册 launchd' '$WORK/first.out'"

manage_agy_infinite_n > "$WORK/second.out" 2>&1
SECOND_RC=$?
check "再次选择且上游未变：不重复下载/安装，只确保代理可用" "[ '$SECOND_RC' -eq 0 ] && [ '$SNAP_CALLS' -eq 1 ] && [ '$INSTALL_CALLS' -eq 1 ] && [ '$START_CALLS' -eq 2 ]"
check "输出已是最新版本" "grep -q '反重力无限N 已是最新版本 v3.9.9' '$WORK/second.out' && grep -q '^LAST_RESULT=up-to-date$' '$SSTATE'"

echo "== 打开工具箱菜单的静默巡检：同版本新提交自动更新 =="
UPSTREAM_COMMIT="$ag_inf_commit_b"
agy_inf_auto_update_if_installed > "$WORK/auto-new.out" 2>&1
AUTO_RC=$?
check "菜单钩子发现新提交并自动更新部署" "[ '$AUTO_RC' -eq 0 ] && [ '$SNAP_CALLS' -eq 2 ] && [ '$INSTALL_CALLS' -eq 2 ] && grep -q '检测到 反重力无限N 上游有新提交' '$WORK/auto-new.out'"
check "状态推进到新提交" "grep -q '^DEPLOYED_COMMIT=$ag_inf_commit_b$' '$SSTATE' && grep -q '^LAST_RESULT=deployed$' '$SSTATE'"
BEFORE_SNAP=$SNAP_CALLS
agy_inf_auto_update_if_installed > "$WORK/auto-noop.out" 2>&1
check "钩子无更新时不下载不安装且静默" "[ '$SNAP_CALLS' -eq '$BEFORE_SNAP' ] && [ ! -s '$WORK/auto-noop.out' ]"

echo "== 上游发新版本：自动更新并保留旧运行目录备份 =="
UPSTREAM_VER="4.0.0"; UPSTREAM_COMMIT="$ag_inf_commit_c"
cp -R "$UPSTREAM_KIT" "$WORK/upstream-v2"
printf '{\n  "name": "agarmor",\n  "version": "4.0.0"\n}\n' > "$WORK/upstream-v2/package.json"
UPSTREAM_KIT="$WORK/upstream-v2"
manage_agy_infinite_n > "$WORK/ver.out" 2>&1
VER_RC=$?
check "新版本提示 v3.9.9 → v4.0.0 并成功更新" "[ '$VER_RC' -eq 0 ] && grep -q '发现上游新版本：v3.9.9 → v4.0.0' '$WORK/ver.out' && [ '$SNAP_CALLS' -eq 3 ] && [ '$INSTALL_CALLS' -eq 3 ]"
check "状态更新到 4.0.0 / cccc" "grep -q '^INSTALLED_VERSION=4.0.0$' '$SSTATE' && grep -q '^DEPLOYED_COMMIT=$ag_inf_commit_c$' '$SSTATE' && grep -q '^SOURCE_VERSION=4.0.0$' '$KIT/.box-source'"
check "旧运行目录已备份" "find '$HOME/.local/share/agarmor/backups' -maxdepth 1 -type d -name 'kit-*' | grep -q ."

UPSTREAM_VER="4.1.0"; UPSTREAM_COMMIT="$ag_inf_commit_d"
manage_agy_infinite_n --check > "$WORK/check.out" 2>&1
check "--check 发现更新但不下载不安装" "[ $? -eq 0 ] && grep -q '上游有更新' '$WORK/check.out' && [ '$SNAP_CALLS' -eq 3 ] && [ '$INSTALL_CALLS' -eq 3 ]"
check "--check 不修改状态和运行目录" "grep -q '^INSTALLED_VERSION=4.0.0$' '$SSTATE' && grep -q '^SOURCE_VERSION=4.0.0$' '$KIT/.box-source'"
manage_agy_infinite_n --status > "$WORK/status.out" 2>&1
check "--status 只读显示版本/wrapper/后台说明" "[ $? -eq 0 ] && grep -q '已装版本：4.0.0' '$WORK/status.out' && grep -q 'agy wrapper：已配置' '$WORK/status.out' && grep -q '未注册 launchd' '$WORK/status.out' && [ '$SNAP_CALLS' -eq 3 ] && [ '$INSTALL_CALLS' -eq 3 ]"

echo "== 强制重装 / 离线缓存 / 无缓存断网 =="
UPSTREAM_VER="4.0.0"; UPSTREAM_COMMIT="$ag_inf_commit_c"
BEFORE_SNAP=$SNAP_CALLS; BEFORE_INST=$INSTALL_CALLS
manage_agy_infinite_n --force > "$WORK/force.out" 2>&1
check "--force 同提交也重新下载并安装" "[ $? -eq 0 ] && grep -q '强制重装' '$WORK/force.out' && [ '$SNAP_CALLS' -eq $((BEFORE_SNAP + 1)) ] && [ '$INSTALL_CALLS' -eq $((BEFORE_INST + 1)) ]"

FAIL_FETCH=1
BEFORE_SNAP=$SNAP_CALLS; BEFORE_INST=$INSTALL_CALLS
manage_agy_infinite_n > "$WORK/offline.out" 2>&1
OFF_RC=$?
FAIL_FETCH=0
check "断网但已有缓存：继续使用缓存并确保代理" "[ '$OFF_RC' -eq 0 ] && grep -q '继续使用本机缓存 反重力无限N v4.0.0' '$WORK/offline.out' && [ '$SNAP_CALLS' -eq '$BEFORE_SNAP' ] && [ '$INSTALL_CALLS' -eq '$BEFORE_INST' ] && grep -q '^LAST_RESULT=deployed$' '$SSTATE'"

mkdir -p "$WORK/home-empty"
FAIL_FETCH=1
HOME="$WORK/home-empty" manage_agy_infinite_n > "$WORK/offline-empty.out" 2>&1
EMPTY_RC=$?
FAIL_FETCH=0
check "无缓存且断网：明确失败且不产生 kit" "[ '$EMPTY_RC' -ne 0 ] && grep -q '检查上游失败' '$WORK/offline-empty.out' && [ ! -d '$WORK/home-empty/.local/share/agarmor/kit' ]"

echo "== 失败回滚：安装失败 / 代理启动失败 / 全新安装失败 =="
UPSTREAM_VER="4.0.1"; UPSTREAM_COMMIT="$ag_inf_commit_e"
FAIL_INSTALL=1
manage_agy_infinite_n > "$WORK/fail-install.out" 2>&1
FAIL_RC=$?
FAIL_INSTALL=0
check "安装校验失败返回非零并恢复旧 kit" "[ '$FAIL_RC' -ne 0 ] && grep -q '恢复旧版本' '$WORK/fail-install.out' && grep -q '^SOURCE_VERSION=4.0.0$' '$KIT/.box-source' && grep -q '^SOURCE_COMMIT=$ag_inf_commit_c$' '$KIT/.box-source'"
check "失败状态保留上次成功部署提交" "grep -q '^LAST_RESULT=failed$' '$SSTATE' && grep -q '^DEPLOYED_COMMIT=$ag_inf_commit_c$' '$SSTATE'"

UPSTREAM_VER="4.0.2"; UPSTREAM_COMMIT="$ag_inf_commit_f"
FAIL_START=1
manage_agy_infinite_n > "$WORK/fail-start.out" 2>&1
FS_RC=$?
FAIL_START=0
check "代理启动失败也回滚旧 kit 并返回非零" "[ '$FS_RC' -ne 0 ] && grep -q '本地代理未能启动，正在恢复旧版本' '$WORK/fail-start.out' && grep -q '^SOURCE_VERSION=4.0.0$' '$KIT/.box-source' && grep -q '^LAST_RESULT=failed$' '$SSTATE'"

FRESH2="$WORK/fresh-fail"
mkdir -p "$FRESH2/.local/bin"
printf '#!/bin/sh\necho fake-fresh-agy\n# padding padding\n' > "$FRESH2/.local/bin/agy"
chmod 755 "$FRESH2/.local/bin/agy"
FRESH2_SUM="$(shasum "$FRESH2/.local/bin/agy" | awk '{print $1}')"
UPSTREAM_VER="3.9.9"; UPSTREAM_COMMIT="$ag_inf_commit_a"; UPSTREAM_KIT="$WORK/upstream-v1"
FAIL_INSTALL=1
HOME="$FRESH2" manage_agy_infinite_n > "$WORK/fresh-fail.out" 2>&1
FRESH_FAIL_RC=$?
FAIL_INSTALL=0
check "全新安装失败：还原直装 agy、移除 wrapper 与 kit" "[ '$FRESH_FAIL_RC' -ne 0 ] && [ -f '$FRESH2/.local/bin/agy' ] && [ ! -f '$FRESH2/.local/bin/agy.real' ] && ! grep -q 'agarmor agy wrapper' '$FRESH2/.local/bin/agy' && [ \"\$(shasum '$FRESH2/.local/bin/agy' | awk '{print \$1}')\" = '$FRESH2_SUM' ] && [ ! -d '$FRESH2/.local/share/agarmor/kit' ]"

echo "== CLI 升级后同一上游提交必须重新校验 =="
UPSTREAM_VER="4.0.0"; UPSTREAM_COMMIT="$ag_inf_commit_c"; UPSTREAM_KIT="$WORK/upstream-v2"
UPGRADE="$WORK/upgrade"
mkdir -p "$UPGRADE"
cp -R "$HOME/." "$UPGRADE/"
U_STATE="$UPGRADE/.local/state/agarmor-infinite-n/state"
U_REAL="$UPGRADE/.local/bin/agy.real"
U_ENTRY="$UPGRADE/.local/bin/agy"
OLD_SIZE="$(agy_inf_state_get AGY_REAL_SIZE "$U_STATE")"
printf '#!/bin/sh\necho 1.6.3\n' > "$U_REAL"
cp "$U_REAL" "$WORK/expected-163"
BEFORE_SNAP=$SNAP_CALLS; BEFORE_INST=$INSTALL_CALLS
FAIL_INSTALL=1
HOME="$UPGRADE" manage_agy_infinite_n > "$WORK/retry-fail.out" 2>&1
RETRY_RC=$?
FAIL_INSTALL=0
if [ "$RETRY_RC" -ne 0 ] && [ "$INSTALL_CALLS" -eq $((BEFORE_INST+1)) ] &&
   cmp -s "$U_REAL" "$WORK/expected-163" && agy_inf_is_wrapper "$U_ENTRY" &&
   [ "$(agy_inf_state_get AGY_REAL_SIZE "$U_STATE")" = "$OLD_SIZE" ] &&
   [ "$(agy_inf_state_get LAST_RESULT "$U_STATE")" = failed ]; then
    ok "校验失败恢复用户刚更新的 CLI，保留上次成功指纹"
else
    bad "失败后 CLI 或指纹不正确"
fi
FAIL_FETCH=1
if HOME="$UPGRADE" manage_agy_infinite_n > "$WORK/retry-ok.out" 2>&1 &&
   [ "$INSTALL_CALLS" -eq $((BEFORE_INST+2)) ] && [ "$SNAP_CALLS" -eq "$BEFORE_SNAP" ] &&
   agy_inf_current "$UPGRADE" "$U_STATE" "$ag_inf_commit_c"; then
    ok "离线复用缓存重新校验 1.6.3，成功后更新指纹"
else
    bad "离线校验失败"
fi
FAIL_FETCH=0
printf '\n# new binary\n' >> "$U_REAL"
if HOME="$UPGRADE" agy_inf_auto_update_if_installed > "$WORK/patrol.out" 2>&1 &&
   [ "$INSTALL_CALLS" -eq $((BEFORE_INST+3)) ] && [ "$SNAP_CALLS" -eq "$BEFORE_SNAP" ]; then
    ok "上游未变时菜单巡检仍识别 agy.real 变化"
else
    bad "巡检漏掉 CLI 变化"
fi
cp "$WORK/expected-163" "$U_ENTRY"
if HOME="$UPGRADE" manage_agy_infinite_n > "$WORK/new-entry.out" 2>&1 &&
   cmp -s "$U_REAL" "$WORK/expected-163" && agy_inf_is_wrapper "$U_ENTRY" &&
   [ "$INSTALL_CALLS" -eq $((BEFORE_INST+4)) ]; then
    ok "更新器覆盖 agy 时采用新版入口，保留原备份"
else
    bad "新版入口被丢弃"
fi
FAIL_SNAP=1
cp "$WORK/expected-163" "$U_ENTRY"
if ! HOME="$UPGRADE" manage_agy_infinite_n --force > "$WORK/no-snapshot.out" 2>&1 &&
   cmp -s "$U_ENTRY" "$WORK/expected-163"; then
    ok "下载失败不覆盖 CLI 入口"
else
    bad "下载失败仍改写入口"
fi
FAIL_SNAP=0

echo "== 卸载：停止代理、还原直装 agy、清理运行目录 =="
manage_agy_infinite_n --uninstall > "$WORK/uninstall.out" 2>&1
UN_RC=$?
check "卸载返回成功" "[ '$UN_RC' -eq 0 ] && grep -q '已卸载 反重力无限N' '$WORK/uninstall.out'"
check "wrapper 已移除，agy 恢复为可执行原件" "[ -f '$HOME/.local/bin/agy' ] && [ ! -f '$HOME/.local/bin/agy.real' ] && ! grep -q 'agarmor agy wrapper' '$HOME/.local/bin/agy' && [ \"\$(shasum '$HOME/.local/bin/agy' | awk '{print \$1}')\" = \"\$(shasum '$HOME/agy.original.bak' | awk '{print \$1}')\" ]"
check "运行目录与 Box 状态已清理，原件备份保留" "[ ! -d '$HOME/.local/share/agarmor/kit' ] && [ ! -d '$HOME/.local/share/agarmor/node' ] && [ ! -d '$HOME/.local/state/agarmor-infinite-n' ] && [ -f '$HOME/agy.original.bak' ]"

echo "== 状态栏 N 标志：真实生成脚本 + 隔离 HOME =="
check "首次安装同时写入 agy 状态栏脚本与配置" "[ -f '$HOME/.config/antigravity-cli/statusline.py' ] && grep -q 'def armor_enabled' '$HOME/.config/antigravity-cli/statusline.py' && grep -q '\"statusLine\"' '$HOME/.gemini/antigravity-cli/settings.json' && grep -q 'statusline.py' '$HOME/.gemini/antigravity-cli/settings.json'"

SL_HOME="$WORK/statusline-home"
mkdir -p "$SL_HOME/.local/share/agarmor/kit" "$SL_HOME/.local/state/agarmor-infinite-n" "$SL_HOME/.local/bin"
: > "$SL_HOME/.local/share/agarmor/kit/.box-source"
printf 'DEPLOYED_COMMIT=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\nLAST_RESULT=deployed\n' > "$SL_HOME/.local/state/agarmor-infinite-n/state"
printf '#!/bin/sh\n# agarmor agy wrapper\nexec "$HOME/.local/bin/agy.real" "$@"\n' > "$SL_HOME/.local/bin/agy"
chmod 755 "$SL_HOME/.local/bin/agy"
printf '#!/bin/sh\nexit 0\n' > "$SL_HOME/.local/bin/agy.real"
chmod 755 "$SL_HOME/.local/bin/agy.real"
SL_SCRIPT="$WORK/statusline-generated.py"
write_agy_statusline_script "$SL_SCRIPT" > "$WORK/sl-gen.out" 2>&1
check "Box 可生成带 N 标志逻辑的自定义状态栏脚本" "[ $? -eq 0 ] && grep -q 'def armor_enabled' '$SL_SCRIPT' && grep -q 'def armor_badge' '$SL_SCRIPT' && grep -q 'align_with_badge' '$SL_SCRIPT' && /usr/bin/python3 -m py_compile '$SL_SCRIPT'"
SL_REAL="$SL_HOME/.local/bin/agy.real"
read -r SL_SIZE SL_MTIME < <(python3 -c 'import os,sys; s=os.stat(sys.argv[1]); print(s.st_size,int(s.st_mtime))' "$SL_REAL")
sl_write_state() {
    printf 'DEPLOYED_COMMIT=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\nLAST_RESULT=deployed\nAGY_REAL_SIZE=%s\nAGY_REAL_MTIME=%s\n' "$1" "$2" > "$SL_HOME/.local/state/agarmor-infinite-n/state"
}
sl_write_state "$SL_SIZE" "$SL_MTIME"
cat > "$WORK/sl_render.py" <<'PYSL'
import importlib.util
import json
import sys

path, healthy, active = sys.argv[1:4]
spec = importlib.util.spec_from_file_location("box_statusline_under_test", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
mod.armor_proxy_healthy = lambda: healthy == "1"
print(mod.render(json.loads(sys.argv[4])))
PYSL
SL_PAYLOAD='{"terminal_width":100,"model":{"id":"Gemini Neon (Medium)"},"agent_state":"active","plan_tier":"Google AI Pro","quota":{"gemini-5h":{"remaining_fraction":0.72,"reset_in_seconds":7200},"gemini-weekly":{"remaining_fraction":0.83,"reset_in_seconds":360000}}}'
HOME="$SL_HOME" NO_COLOR=1 AGY_INFINITE_N_ACTIVE=1 /usr/bin/python3 "$WORK/sl_render.py" "$SL_SCRIPT" 1 1 "$SL_PAYLOAD" > "$WORK/sl-on.out" 2>&1
check "装甲已部署、wrapper 标记存在、二进制一致且代理存活：N 显示在额度文字紧左侧" "grep -q '^ *N Google AI Pro | ' '$WORK/sl-on.out'"
HOME="$SL_HOME" env -u NO_COLOR AGY_INFINITE_N_ACTIVE=1 /usr/bin/python3 "$WORK/sl_render.py" "$SL_SCRIPT" 1 1 "$SL_PAYLOAD" > "$WORK/sl-color.out" 2>&1
check "彩色终端使用橘色底黑字加粗 N 徽标" "grep -q '1;30;48;5;208m N' '$WORK/sl-color.out' && grep -q 'Google AI Pro' '$WORK/sl-color.out'"
HOME="$SL_HOME" env -u AGY_INFINITE_N_ACTIVE NO_COLOR=1 /usr/bin/python3 "$WORK/sl_render.py" "$SL_SCRIPT" 1 1 "$SL_PAYLOAD" > "$WORK/sl-noenv.out" 2>&1
check "不是经装甲 wrapper 启动（无 AGY_INFINITE_N_ACTIVE=1）：不显示 N" "grep -q '^ *Google AI Pro | ' '$WORK/sl-noenv.out' && ! grep -q '^ *N ' '$WORK/sl-noenv.out'"
HOME="$SL_HOME" NO_COLOR=1 AGY_INFINITE_N_ACTIVE=1 /usr/bin/python3 "$WORK/sl_render.py" "$SL_SCRIPT" 0 1 "$SL_PAYLOAD" > "$WORK/sl-proxydown.out" 2>&1
check "本地代理失效/不可达：不显示 N" "grep -q '^ *Google AI Pro | ' '$WORK/sl-proxydown.out' && ! grep -q '^ *N ' '$WORK/sl-proxydown.out'"
sl_write_state "$((SL_SIZE + 1))" "$SL_MTIME"
HOME="$SL_HOME" NO_COLOR=1 AGY_INFINITE_N_ACTIVE=1 /usr/bin/python3 "$WORK/sl_render.py" "$SL_SCRIPT" 1 1 "$SL_PAYLOAD" > "$WORK/sl-fingerprint.out" 2>&1
check "agy.real 被替换/改动导致指纹不一致：不显示 N" "! grep -q '^ *N ' '$WORK/sl-fingerprint.out'"
printf 'DEPLOYED_COMMIT=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\nLAST_RESULT=failed\nAGY_REAL_SIZE=%s\nAGY_REAL_MTIME=%s\n' "$SL_SIZE" "$SL_MTIME" > "$SL_HOME/.local/state/agarmor-infinite-n/state"
HOME="$SL_HOME" NO_COLOR=1 AGY_INFINITE_N_ACTIVE=1 /usr/bin/python3 "$WORK/sl_render.py" "$SL_SCRIPT" 1 1 "$SL_PAYLOAD" > "$WORK/sl-old-fail.out" 2>&1
check "保留旧提交但最近一次部署失败时隐藏 N" "grep -q '^ *Google AI Pro | ' '$WORK/sl-old-fail.out' && ! grep -q '^ *N ' '$WORK/sl-old-fail.out'"
printf 'DEPLOYED_COMMIT=\nLAST_RESULT=failed\nAGY_REAL_SIZE=%s\nAGY_REAL_MTIME=%s\n' "$SL_SIZE" "$SL_MTIME" > "$SL_HOME/.local/state/agarmor-infinite-n/state"
HOME="$SL_HOME" NO_COLOR=1 AGY_INFINITE_N_ACTIVE=1 /usr/bin/python3 "$WORK/sl_render.py" "$SL_SCRIPT" 1 1 "$SL_PAYLOAD" > "$WORK/sl-failed.out" 2>&1
check "没有成功部署提交记录时不显示 N" "! grep -q '^ *N ' '$WORK/sl-failed.out'"
sl_write_state "$SL_SIZE" "$SL_MTIME"
printf '#!/bin/sh\nexec "$HOME/.local/bin/agy.real" "$@"\n' > "$SL_HOME/.local/bin/agy"
HOME="$SL_HOME" NO_COLOR=1 AGY_INFINITE_N_ACTIVE=1 /usr/bin/python3 "$WORK/sl_render.py" "$SL_SCRIPT" 1 1 "$SL_PAYLOAD" > "$WORK/sl-nowrapper.out" 2>&1
check "wrapper 不是本功能的装甲 wrapper 时不显示 N" "! grep -q '^ *N ' '$WORK/sl-nowrapper.out'"
rm -f "$SL_HOME/.local/state/agarmor-infinite-n/state"
printf '#!/bin/sh\n# agarmor agy wrapper\nexec "$HOME/.local/bin/agy.real" "$@"\n' > "$SL_HOME/.local/bin/agy"
HOME="$SL_HOME" NO_COLOR=1 AGY_INFINITE_N_ACTIVE=1 /usr/bin/python3 "$WORK/sl_render.py" "$SL_SCRIPT" 1 1 "$SL_PAYLOAD" > "$WORK/sl-off.out" 2>&1
check "未部署/已卸载：状态栏不显示 N" "grep -q '^ *Google AI Pro | ' '$WORK/sl-off.out' && ! grep -q '^ *N ' '$WORK/sl-off.out'"

SL_HOME2="$WORK/statusline-settings-home"
mkdir -p "$SL_HOME2/.gemini/antigravity-cli"
printf '{\n  "model": "KeepMe",\n  "permissions": {"allow": ["read_file"]}\n}\n' > "$SL_HOME2/.gemini/antigravity-cli/settings.json"
agy_inf_ensure_statusline "$SL_HOME2" "$(id -un)" > "$WORK/sl-ensure.out" 2>&1
check "ensure_statusline 创建脚本并只合并 statusLine（保留原设置）" "[ $? -eq 0 ] && [ -f '$SL_HOME2/.config/antigravity-cli/statusline.py' ] && python3 - '$SL_HOME2/.gemini/antigravity-cli/settings.json' <<'PYCHECK'
import json, sys
d = json.load(open(sys.argv[1]))
assert d['model'] == 'KeepMe'
assert d['permissions'] == {'allow': ['read_file']}
sl = d['statusLine']
assert sl['type'] == 'command' and sl['enabled'] is True and sl['stack_with_default'] is True
assert 'statusline.py' in sl['command'] and 'python3' in sl['command']
PYCHECK"
SL_CFG1="$(shasum "$SL_HOME2/.gemini/antigravity-cli/settings.json" "$SL_HOME2/.config/antigravity-cli/statusline.py" | awk '{print $1}' | tr '\n' ' ')"
agy_inf_ensure_statusline "$SL_HOME2" "$(id -un)" >/dev/null 2>&1
SL_CFG2="$(shasum "$SL_HOME2/.gemini/antigravity-cli/settings.json" "$SL_HOME2/.config/antigravity-cli/statusline.py" | awk '{print $1}' | tr '\n' ' ')"
check "重复写入状态栏配置幂等" "[ '$SL_CFG1' = '$SL_CFG2' ]"

echo ""
echo "=============================================="
printf '通过 %d 项，失败 %d 项\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
