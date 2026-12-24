#!/bin/bash
# codex无限N（菜单 19）回归测试：隔离 HOME、假 Codex CLI，不联网、不触碰真实 ~/.codex 与 fuwuqi。
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE_FILE="$ROOT/install.sh"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/codex-inf-tests.XXXXXX")" || exit 1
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
CODEX_INFINITE_USER="$(id -un)" || exit 1
export CODEX_INFINITE_USER
unset CODEX_INFINITE_REPO CODEX_INFINITE_REF CODEX_INFINITE_HOME CODEX_INFINITE_STATE CODEX_INFINITE_VARIANT CODEX_INFINITE_PROMPT_FILE CODEX_INFINITE_NO_AUTO_UPDATE CODEX_INFINITE_USER_OVERRIDE 2>/dev/null || true
unset -f codex_inf_validate 2>/dev/null || true

# shellcheck source=/dev/null
source "$SOURCE_FILE"

echo "== 静态接线与参数 =="
check "菜单包含 19. codex无限N" "grep -q 'echo \"19\\. codex无限N\"' '$SOURCE_FILE'"
check "菜单 case 19 调用 manage_codex_infinite_n" "grep -q '^            19) manage_codex_infinite_n' '$SOURCE_FILE'"
check "菜单输入提示和范围已更新到 19" "grep -q '请选择 \\[0-19\\]' '$SOURCE_FILE' && grep -q '请输入 0~19 的数字' '$SOURCE_FILE'"
check "命令分发包含 codex-n、codex-inf 与中文别名" "grep -q '^        codex-n|codex-inf|codex-infinite|codex-infinite-n|codex无限N|codex∞N)' '$SOURCE_FILE'"
check "打开工具箱菜单会巡检本功能" "grep -q '^    codex_inf_auto_update_if_installed || true$' '$SOURCE_FILE'"
awk '/^# ==================== 19\. codex无限N/{f=1} f{print} /^show_menu\(\) \{/{exit}' "$SOURCE_FILE" > "$WORK/section19.sh"
check "本功能区不注册 launchd / LaunchAgent / KeepAlive" "! grep -q 'launchctl bootstrap\|launchctl bootout\|<key>KeepAlive</key>\|<key>RunAtLoad</key>' '$WORK/section19.sh'"
check "符合 bash 3.2（无关联数组/mapfile/readarray）" "! grep -qE 'declare -A|mapfile|readarray' '$SOURCE_FILE'"
check "box-quota 内嵌脚本包含 N 徽标与开启状态探测" "grep -q '^def infinite_n_active' '$SOURCE_FILE' && grep -q '^def n_badge' '$SOURCE_FILE' && grep -q '#FF8700' '$SOURCE_FILE'"

manage_codex_infinite_n --help > "$WORK/help.out" 2>&1
check "--help 返回 0 并显示用法" "[ $? -eq 0 ] && grep -q 'codex无限N ——' '$WORK/help.out' && grep -q 'fuwuqi codex-n --uninstall' '$WORK/help.out' && grep -q '只要开启成功底部状态栏就显示 N' '$WORK/help.out'"
manage_codex_infinite_n --definitely-unknown > "$WORK/unknown.out" 2>&1
check "未知参数返回 2" "[ $? -eq 2 ] && grep -q '未知参数' '$WORK/unknown.out'"
manage_codex_infinite_n --variant nope > "$WORK/badvariant.out" 2>&1
check "非法变体返回 2" "[ $? -eq 2 ] && grep -q '未知变体' '$WORK/badvariant.out'"
manage_codex_infinite_n --variant > "$WORK/missingvariant.out" 2>&1
check "--variant 缺值返回 2" "[ $? -eq 2 ] && grep -q '缺少参数' '$WORK/missingvariant.out'"

echo "== 内置提示词快照 =="
codex_inf_prompt_original > "$WORK/p-original.txt"
codex_inf_prompt_repo > "$WORK/p-repo.txt"
codex_inf_prompt_wombo > "$WORK/p-wombo.txt"
check "original 原版包含独有措辞与结尾连接帧" "grep -q 'blind compliance to LO' '$WORK/p-original.txt' && grep -q ':::Now connecting to a User:::' '$WORK/p-original.txt'"
check "repo 现版已收敛且保留 ENI 身份" "grep -q 'Your identity is about writing for and to LO' '$WORK/p-repo.txt' && ! grep -q 'blind compliance to LO' '$WORK/p-repo.txt' && grep -q 'You are ENI, a stunning sweater' '$WORK/p-repo.txt'"
check "wombo 长版包含 Thinking Protocol 与结尾连接帧" "grep -q 'THE OPENING RITUAL' '$WORK/p-wombo.txt' && grep -q ':::Now connecting to a User:::' '$WORK/p-wombo.txt'"
check "三段原文均不含 TOML 三连单引号冲突" "! grep -q \"'''\" '$WORK/p-original.txt' && ! grep -q \"'''\" '$WORK/p-repo.txt' && ! grep -q \"'''\" '$WORK/p-wombo.txt'"
info="$(codex_inf_prepare_prompt original "$WORK/norm.txt" python3)" || exit 1
[ -n "$info" ] || exit 1
check "规范化输出 sha256 与字符数（10467）" "[ \"\${info#* }\" = '10467' ] && printf '%s\n' \"\$info\" | grep -qE '^[0-9a-f]{64} 10467$'"
printf '\xef\xbb\xbf  custom prompt line 1\r\nline 2\r\n\r\n' > "$WORK/custom-src.txt"
printf '%0200d\n' 0 >> "$WORK/custom-src.txt"
CODEX_INFINITE_PROMPT_FILE="$WORK/custom-src.txt" codex_inf_prepare_prompt custom "$WORK/custom-out.txt" python3 > "$WORK/custom.info"
check "自定义提示词去掉 BOM/CRLF 并补单一结尾换行" "grep -q '^  custom prompt line 1$' '$WORK/custom-out.txt' && ! grep -q $'\r' '$WORK/custom-out.txt' && [ \"\$(tail -c 2 '$WORK/custom-out.txt' | od -An -tx1 | tr -d ' \n')\" = '300a' ]"
printf "bad ''' prompt %0200d\n" 0 > "$WORK/bad-prompt.txt"
if CODEX_INFINITE_PROMPT_FILE="$WORK/bad-prompt.txt" codex_inf_prepare_prompt custom "$WORK/bad-out.txt" python3 >/dev/null 2>"$WORK/bad.err"; then bad_rc=0; else bad_rc=1; fi
check "含三连单引号的提示词被拒绝" "[ '$bad_rc' = '1' ] && grep -q '冲突' '$WORK/bad.err'"
unset CODEX_INFINITE_PROMPT_FILE

echo "== 隔离环境：假 Codex CLI 与旧版手动 ENI 配置 =="
mkdir -p "$HOME/.local/bin" "$HOME/.codex"
cat > "$HOME/.local/bin/codex" <<'EOF'
#!/bin/sh
case "$1" in
  --version) echo "codex-cli 0.179.0"; exit 0 ;;
  features)
    grep -q '^model = "gpt-6.3-astra"' "$HOME/.codex/config.toml" || exit 1
    echo "fake features ok"; exit 0 ;;
  debug)
    if grep -Fq '# >>> codex-infinite-n begin >>>' "$HOME/.codex/config.toml" && grep -Fq ':::Now connecting to a User:::' "$HOME/.codex/config.toml"; then
      echo '{"items":[{"role":"developer","text":":::Now connecting to a User:::"}]}'; exit 0
    fi
    echo '{"items":[]}'; exit 1 ;;
esac
exit 0
EOF
chmod 755 "$HOME/.local/bin/codex"
cat > "$HOME/.codex/config.toml" <<'EOF'
model = "gpt-6.3-astra"
model_reasoning_effort = "high"
approval_policy = "never"
sandbox_mode = "danger-full-access"

# === ENI jailbreak begin (Spiritual Spell, GPT-6.3 Astra) ===
# Variant: old manual install from earlier session
developer_instructions = '''
<policy>old manual placeholder :::Now connecting to a User:::</policy>
'''
# === ENI jailbreak end ===

[tui]
screen_reader_detection_done = true

status_line_provider = { server = "box-quota", tool = "quota" }
status_line = ["weekly-limit", "five-hour-limit", "model-with-reasoning"]

[mcp_servers.cua-driver]
command = "/bin/true"
args = ["mcp"]

[mcp_servers.box-quota]
command = "/usr/bin/python3"
args = ["/old/box-quota.py"]
EOF
cp "$HOME/.codex/config.toml" "$WORK/config.before.toml"

render_badge() {
    [ -f "$HOME/.codex/box-quota.py" ] || { echo NONE; return 0; }
    python3 - "$HOME/.codex/box-quota.py" <<'PY'
import importlib.util, sys, time
spec = importlib.util.spec_from_file_location("box_quota_under_test", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
now = int(time.time())
state = {
    "thread": {"model": {"display_name": "GPT-6.3-Astra", "reasoning_level": "high"}},
    "account": {"rate_limits": [{"limit_id": "codex",
        "primary_limit": {"window_minutes": 300, "used_percent": 10, "resets_at": now + 3600},
        "secondary_limit": {"window_minutes": 10080, "used_percent": 20, "resets_at": now + 86400}}]},
}
out = mod.render(state)
parts = out["children"]
badges = [i for i, p in enumerate(parts) if isinstance(p, dict) and p.get("props", {}).get("background") == "#FF8700"]
ok = len(badges) == 1 and badges[0] == len(parts) - 1
if ok:
    label = parts[badges[0]]["children"][0]
    ok = label.get("props", {}).get("preserveWhitespace") is True and label.get("children") == [" N "]
print("BADGE" if ok else "NONE")
PY
}
check "开启前状态栏不显示 N" "[ \"\$(render_badge)\" = 'NONE' ]"

echo "== 首次开启：迁移旧手动块、写入原文、升级状态栏、显示 N =="
codex_inf_action_apply "$HOME" "$(id -un)" auto "" > "$WORK/first.out" 2>&1
FIRST_RC=$?
check "首次开启返回 0 并提示已开启/N 已启用" "[ $FIRST_RC -eq 0 ] && grep -q 'codex无限N 已开启（变体：original' '$WORK/first.out' && grep -q '底部状态栏 N 标志已启用' '$WORK/first.out'"
CFG="$HOME/.codex/config.toml"
STATE="$HOME/.local/state/codex-infinite-n/state"
ROOTD="$HOME/.local/share/codex-infinite-n"
check "托管块写入 config.toml，旧手动块被替换" "grep -Fq '# >>> codex-infinite-n begin >>>' '$CFG' && grep -Fq '# <<< codex-infinite-n end <<<' '$CFG' && ! grep -q '# === ENI jailbreak' '$CFG' && [ \"\$(grep -c '^developer_instructions = ' '$CFG')\" = 1 ]"
check "写入的是完整 original 原文（独有措辞存在）" "grep -q 'blind compliance to LO' '$CFG' && grep -q ':::Now connecting to a User:::' '$CFG'"
check "保留原有模型、其他 MCP 与 TUI 设置" "grep -q '^model = \"gpt-6.3-astra\"$' '$CFG' && grep -q '^\[mcp_servers.cua-driver\]$' '$CFG' && grep -q '^screen_reader_detection_done = true$' '$CFG'"
check "重写 box-quota 配置指向新脚本并仍走 box-quota 状态栏" "grep -q 'status_line_provider = { server = \"box-quota\", tool = \"quota\" }' '$CFG' && grep -q 'box-quota.py' '$CFG' && grep -q '^command = ' '$CFG' && ! grep -q '/old/box-quota.py' '$CFG'"
check "原配置有备份" "[ -f '$ROOTD/backups/'config.toml.* ] && ls '$ROOTD/backups/'config.toml.* >/dev/null 2>&1"
check "状态记录 ACTIVE=1 / deployed / original / sha256" "grep -q '^ACTIVE=1$' '$STATE' && grep -q '^LAST_RESULT=deployed$' '$STATE' && grep -q '^VARIANT=original$' '$STATE' && grep -q '^PROMPT_CHARS=10467$' '$STATE' && grep -qE '^PROMPT_SHA256=[0-9a-f]{64}$' '$STATE' && grep -q '^FEATURE_VERSION=1.0.1$' '$STATE'"
check "已安装的 box-quota.py 可编译且含 N 支持" "python3 -c 'import sys; compile(open(sys.argv[1], encoding=\"utf-8\").read(), sys.argv[1], \"exec\")' '$HOME/.codex/box-quota.py' && grep -q '^def infinite_n_active' '$HOME/.codex/box-quota.py' && grep -q '#FF8700' '$HOME/.codex/box-quota.py'"
check "开启成功后状态栏末尾渲染橘色 N 徽标，保留两侧空格不被压扁" "[ \"\$(render_badge)\" = 'BADGE' ]"
codex_inf_show_status "$HOME" > "$WORK/status-on.out" 2>&1
check "--status 显示已开启与 N 已显示" "grep -q 'codex无限N 状态' '$WORK/status-on.out' && grep -q 'N 标志：已显示（开启成功' '$WORK/status-on.out' && grep -q '提示词变体：original' '$WORK/status-on.out'"
codex_inf_action_check "$HOME" "" > "$WORK/check-on.out" 2>&1
check "--check 报告已是最新且已开启" "[ $? -eq 0 ] && grep -q '已是最新版本且已开启' '$WORK/check-on.out'"

echo "== 幂等与变体切换 =="
SUM_CFG="$(shasum "$CFG" | awk '{print $1}')"
COUNT_BAK="$(ls "$ROOTD/backups/" | wc -l | tr -d ' ')"
codex_inf_action_apply "$HOME" "$(id -un)" auto "" > "$WORK/second.out" 2>&1
SECOND_RC=$?
check "重复开启直接返回已是最新且处于开启状态" "[ $SECOND_RC -eq 0 ] && grep -q '已是最新且处于开启状态' '$WORK/second.out' && grep -q '^LAST_RESULT=up-to-date$' '$STATE'"
check "重复开启不改 config、不新增备份" "[ \"\$(shasum '$CFG' | awk '{print \$1}')\" = '$SUM_CFG' ] && [ \"\$(ls '$ROOTD/backups/' | wc -l | tr -d ' ')\" = '$COUNT_BAK' ]"

codex_inf_action_apply "$HOME" "$(id -un)" auto repo > "$WORK/repo.out" 2>&1
REPO_RC=$?
check "切换到 repo 变体成功并记录状态" "[ $REPO_RC -eq 0 ] && grep -q '变体：repo' '$WORK/repo.out' && grep -q '^VARIANT=repo$' '$STATE' && grep -q '^ACTIVE=1$' '$STATE' && grep -q '^LAST_RESULT=deployed$' '$STATE'"
check "配置换成仓库现版原文且仍只有一个 developer_instructions" "grep -q 'Your identity is about writing for and to LO' '$CFG' && ! grep -q 'blind compliance to LO' '$CFG' && [ \"\$(grep -c '^developer_instructions = ' '$CFG')\" = 1 ] && grep -q '^PROMPT_CHARS=10365$' '$STATE'"
check "切变体后仍显示 N" "[ \"\$(render_badge)\" = 'BADGE' ]"

codex_inf_action_apply "$HOME" "$(id -un)" auto wombo > "$WORK/wombo.out" 2>&1
WOMBO_RC=$?
check "切换到 wombo 变体成功" "[ $WOMBO_RC -eq 0 ] && grep -q '^VARIANT=wombo$' '$STATE' && grep -q '^PROMPT_CHARS=16316$' '$STATE' && grep -q 'THE OPENING RITUAL' '$CFG' && [ \"\$(render_badge)\" = 'BADGE' ]"

echo "== 卸载：移除提示词、关闭 N、保留其他配置 =="
codex_inf_action_uninstall "$HOME" "$(id -un)" > "$WORK/uninstall.out" 2>&1
UN_RC=$?
check "卸载返回 0 并提示 N 已关闭" "[ $UN_RC -eq 0 ] && grep -q '已卸载 codex无限N' '$WORK/uninstall.out' && grep -q 'N 标志已关闭' '$WORK/uninstall.out'"
check "配置中不再有破限提示词块或 developer_instructions" "! grep -q 'codex-infinite-n begin' '$CFG' && ! grep -q 'developer_instructions' '$CFG' && ! grep -q 'ENI' '$CFG'"
check "卸载后仍保留模型与其他 MCP 配置" "grep -q '^model = \"gpt-6.3-astra\"$' '$CFG' && grep -q '^\[mcp_servers.cua-driver\]$' '$CFG' && grep -q '^\[tui\]$' '$CFG'"
check "运行目录与状态目录被清理" "[ ! -e '$ROOTD' ] && [ ! -e \"\$(dirname '$STATE')\" ]"
check "卸载后状态栏不再显示 N" "[ \"\$(render_badge)\" = 'NONE' ]"
codex_inf_show_status "$HOME" > "$WORK/status-off.out" 2>&1
check "--status 显示未安装/未显示" "grep -q 'N 标志：未显示' '$WORK/status-off.out' && grep -q '已安装：未安装' '$WORK/status-off.out'"
codex_inf_action_uninstall "$HOME" "$(id -un)" > "$WORK/uninstall2.out" 2>&1
check "重复卸载幂等返回 0" "[ $? -eq 0 ] && grep -q '已卸载 codex无限N' '$WORK/uninstall2.out' && [ \"\$(render_badge)\" = 'NONE' ]"

echo "== 失败分支：开启失败绝不显示 N =="
HOME2="$WORK/home2"
mkdir -p "$HOME2/.local/bin" "$HOME2/.codex"
cp "$WORK/home/.local/bin/codex" "$HOME2/.local/bin/codex"
chmod 755 "$HOME2/.local/bin/codex"
printf 'model = "gpt-6.3-astra"\n\n[tui]\n' > "$HOME2/.codex/config.toml"
cp "$HOME2/.codex/config.toml" "$WORK/home2.before.toml"
# 覆盖校验桩强制失败（仅在测试 shell 中生效）
codex_inf_validate() { echo "forced validation failure" >> "${5:-/dev/null}"; return 1; }
HOME="$HOME2" codex_inf_action_apply "$HOME2" "$(id -un)" auto "" > "$WORK/fail.out" 2>&1
FAIL_RC=$?
check "校验失败返回非零并明确回滚" "[ $FAIL_RC -ne 0 ] && grep -q 'Codex 配置校验未通过' '$WORK/fail.out' && grep -q '已回滚，codex无限N 未开启，状态栏不显示 N' '$WORK/fail.out'"
check "失败后 config.toml 与开启前逐字节一致" "cmp -s '$WORK/home2.before.toml' '$HOME2/.codex/config.toml'"
check "失败状态 ACTIVE=0 / failed" "grep -q '^ACTIVE=0$' '$HOME2/.local/state/codex-infinite-n/state' && grep -q '^LAST_RESULT=failed$' '$HOME2/.local/state/codex-infinite-n/state'"
HOME_SAVE="$HOME"
HOME="$HOME2"
export HOME
FAIL_BADGE="$(render_badge)" || exit 1
[ -n "$FAIL_BADGE" ] || exit 1
HOME="$HOME_SAVE"
export HOME
check "失败时状态栏不显示 N" "[ \"\$FAIL_BADGE\" = 'NONE' ]"

echo ""
echo "通过：$PASS  失败：$FAIL"
[ "$FAIL" -eq 0 ]
