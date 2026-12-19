#!/bin/bash
# 菜单 12/13 回归：隔离 HOME，不联网、不触碰真实 Codex/DSH/钥匙串，只验证参数、状态与静态防护。
set -u

BOX_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE_FILE="$BOX_ROOT/install.sh"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/dp-codex-tests.XXXXXX")" || exit 1
WORK="$(cd "$WORK" && pwd -P)" || exit 1
trap 'rm -rf "$WORK"' EXIT

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf '  \033[32mPASS\033[0m %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf '  \033[31mFAIL\033[0m %s\n' "$1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1${3:+ -- $3}"; fi; }

bash -n "$SOURCE_FILE" || { echo "install.sh syntax error"; exit 1; }

mkdir -p "$WORK/home" "$WORK/bin"
# 假 security：避免 --dry-run 的只读扫描读取真实钥匙串
cat > "$WORK/bin/security" <<'PSEOF'
#!/bin/sh
exit 0
PSEOF
chmod +x "$WORK/bin/security"
export PATH="$WORK/bin:$PATH"
export HOME="$WORK/home"
unset DP_INFINITE_NO_AUTO_UPDATE DP_INFINITE_REPO DP_INFINITE_REF DP_DSH_HOME DSH_HOME 2>/dev/null || true

# shellcheck source=/dev/null
source "$SOURCE_FILE"
user_home_dir() { printf '%s\n' "$HOME"; }

echo "== 菜单 13 静态接线与参数校验 =="
check "菜单包含 13. dp无限N" "grep -q 'echo \"13\\. dp无限N\"' '$SOURCE_FILE'"
check "菜单 13 直连 manage_dp_infinite_n" "grep -q '^            13) manage_dp_infinite_n' '$SOURCE_FILE'"
check "命令分发包含 dp 与旧别名" "grep -q '^        dp|dpn|dp无限N|infinite|infinite-gen-n)' '$SOURCE_FILE'"

manage_dp_infinite_n --profile > "$WORK/p1.out" 2>&1
check "--profile 缺值返回 2" "[ $? -eq 2 ] && grep -q -- '--profile 后面需要一个' '$WORK/p1.out'"
manage_dp_infinite_n --profile --update > "$WORK/p2.out" 2>&1
check "--profile 后跟另一个选项返回 2" "[ $? -eq 2 ] && grep -q -- '--profile 后面需要一个' '$WORK/p2.out'"
manage_dp_infinite_n --profile= > "$WORK/p3.out" 2>&1
check "--profile= 空值返回 2" "[ $? -eq 2 ] && grep -q -- '--profile 后面需要一个' '$WORK/p3.out'"
manage_dp_infinite_n --home > "$WORK/p4.out" 2>&1
check "--home 缺值返回 2" "[ $? -eq 2 ] && grep -q -- '--home 后面需要一个' '$WORK/p4.out'"
manage_dp_infinite_n --home= > "$WORK/p5.out" 2>&1
check "--home= 空值返回 2" "[ $? -eq 2 ] && grep -q -- '--home 后面需要一个' '$WORK/p5.out'"
manage_dp_infinite_n --definitely-unknown > "$WORK/p6.out" 2>&1
check "未知参数返回 2" "[ $? -eq 2 ] && grep -q '未知参数' '$WORK/p6.out'"
manage_dp_infinite_n --help > "$WORK/help.out" 2>&1
check "--help 返回 0 并打印用法" "[ $? -eq 0 ] && grep -q 'dp无限N ——' '$WORK/help.out'"

echo "== 菜单 13 远端提交取不到时保留状态 =="
DSH="$WORK/dsh"
mkdir -p "$DSH/profiles/desktop/node_modules/$DP_INFINITE_PLUGIN" "$DSH/plugins/$DP_INFINITE_PLUGIN"
printf '{"name":"profile","version":"1.0.0"}\n' > "$DSH/profiles/desktop/package.json"
printf '{"name":"%s","version":"v9.9"}\n' "$DP_INFINITE_PLUGIN" > "$DSH/plugins/$DP_INFINITE_PLUGIN/package.json"
printf '{"name":"%s","version":"v9.9"}\n' "$DP_INFINITE_PLUGIN" > "$DSH/profiles/desktop/node_modules/$DP_INFINITE_PLUGIN/package.json"
OLD_SHA="9999999999999999999999999999999999999999"
NEW_SHA="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
INSTALL_CALLS=0
INSTALL_ARGS=""
dp_fetch_remote_version() { printf '%s\n' "v9.9"; }
dp_fetch_remote_commit() { return 1; }
dp_install_upstream() { INSTALL_CALLS=$((INSTALL_CALLS + 1)); INSTALL_ARGS="$*"; return 0; }
STATE_DIR="$(dp_state_dir "$DSH")"
dp_write_state "$DSH" v9.9 v9.9 "$OLD_SHA" desktop up-to-date
manage_dp_infinite_n --update --home "$DSH" --profile desktop > "$WORK/up.out" 2>&1
check "提交 SHA 取不到仍识别已是最新且不重装" "[ $? -eq 0 ] && [ '$INSTALL_CALLS' -eq 0 ] && grep -q '已是最新版本' '$WORK/up.out'"
check "手动更新保留原 UPSTREAM_COMMIT" "grep -q '^UPSTREAM_COMMIT=$OLD_SHA$' '$STATE_DIR/state'"

INSTALL_CALLS=0
DP_DSH_HOME="$DSH" dp_auto_update_if_installed > "$WORK/auto.out" 2>&1
check "菜单自动巡检同样保留原 UPSTREAM_COMMIT" "[ '$INSTALL_CALLS' -eq 0 ] && grep -q '^UPSTREAM_COMMIT=$OLD_SHA$' '$STATE_DIR/state'"

# 同版本但上游有新提交：应触发更新
dp_fetch_remote_commit() { printf '%s\n' "$NEW_SHA"; }
INSTALL_CALLS=0
DP_DSH_HOME="$DSH" dp_auto_update_if_installed > "$WORK/auto-new.out" 2>&1
check "同版本新提交触发自动更新并传入新提交" "[ '$INSTALL_CALLS' -eq 1 ] && grep -q '$NEW_SHA' <<< '$INSTALL_ARGS' && grep -q '上游有新提交' '$WORK/auto-new.out'"

# 回滚后暂停自动更新
dp_write_state "$DSH" v9.9 v9.9 "$OLD_SHA" desktop rolled-back
INSTALL_CALLS=0
DP_DSH_HOME="$DSH" dp_auto_update_if_installed > "$WORK/auto-rolled.out" 2>&1
check "手动回滚后自动巡检暂停、不再重装" "[ '$INSTALL_CALLS' -eq 0 ] && [ ! -s '$WORK/auto-rolled.out' ]"

echo "== 菜单 12 参数校验与静态防护 =="
check "Codex TCC 重置以目标用户身份执行" "grep -q 'tccutil reset All %q' '$SOURCE_FILE' && grep -q 'run_as_user \"\$user\" \"\$(printf .tccutil' '$SOURCE_FILE'"
purge_codex_all --user > "$WORK/c1.out" 2>&1
check "彻底清理 Codex --user 缺值返回 2" "[ $? -eq 2 ] && grep -q -- '--user 后面需要一个用户名' '$WORK/c1.out'"
purge_codex_all --user --dry-run > "$WORK/c2.out" 2>&1
check "彻底清理 Codex --user 后跟选项返回 2" "[ $? -eq 2 ] && grep -q -- '--user 后面需要一个用户名' '$WORK/c2.out'"
purge_codex_all --definitely-unknown > "$WORK/c3.out" 2>&1
check "彻底清理 Codex 未知参数返回 2" "[ $? -eq 2 ] && grep -q '未知参数' '$WORK/c3.out'"
purge_codex_all --dry-run --user "$(id -un)" > "$WORK/c4.out" 2>&1
check "Codex 预演在隔离 HOME 中正常完成" "[ $? -eq 0 ] && grep -q '扫描预览' '$WORK/c4.out'"
printf 'KEEP\n' > "$HOME/sentinel.txt"
purge_codex_all --dry-run --user "$(id -un)" > /dev/null 2>&1
check "预演不删除用户文件" "[ -f '$HOME/sentinel.txt' ]"

echo ""
echo "=============================================="
printf '通过 %d 项，失败 %d 项\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
