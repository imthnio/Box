#!/bin/bash
# 菜单 14「清理DSH聊天记录」回归：在临时 HOME 沙箱里构造 DSH 数据，不触碰真实 ~/.dsh、桌面端或进程。
set -u

BOX_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE_FILE="$BOX_ROOT/install.sh"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/dsh-clean-tests.XXXXXX")" || exit 1
WORK="$(cd "$WORK" && pwd -P)" || exit 1
trap 'rm -rf "$WORK"' EXIT

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf '  \033[32mPASS\033[0m %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf '  \033[31mFAIL\033[0m %s\n' "$1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1${3:+ -- $3}"; fi; }

bash -n "$SOURCE_FILE" || { echo "install.sh syntax error"; exit 1; }

echo "== 静态接线与安全模板 =="
check "菜单包含 14. 清理DSH聊天记录" "grep -q 'echo \"14\\. 清理DSH聊天记录\"' '$SOURCE_FILE'"
check "菜单 14 直连 clean_dsh_chats" "grep -q '^            14) clean_dsh_chats' '$SOURCE_FILE'"
check "命令分发包含 dsh-clean" "grep -q '^        dsh-clean|clean-dsh|' '$SOURCE_FILE'"
check "不再使用 macOS 会生成固定文件名的 mktemp 后缀模板" "! grep -q 'mktemp .*XXXXXX\\.py' '$SOURCE_FILE'"
check "临时引擎模板以 XXXXXX 结尾" "grep -q 'box_dsh_clean.XXXXXX\"' '$SOURCE_FILE'"

SB="$WORK/home"
TMPROOT="$WORK/tmp"
FAKEBIN="$WORK/bin"
mkdir -p "$SB" "$TMPROOT" "$FAKEBIN"
# 假 pgrep：让引擎的 stop_dsh_processes 绝不接触真实 DSH / 其他进程
printf '#!/bin/sh\nexit 1\n' > "$FAKEBIN/pgrep"
printf '#!/bin/sh\nexit 0\n' > "$FAKEBIN/osascript"
chmod +x "$FAKEBIN/pgrep" "$FAKEBIN/osascript"
export PATH="$FAKEBIN:$PATH"
export TMPDIR="$TMPROOT"

# shellcheck source=/dev/null
source "$SOURCE_FILE"
user_home_dir() { printf '%s\n' "$SB"; }

echo "== 构造隔离 DSH 夹具 =="
D="$SB/.dsh"
WS="$SB/Documents/deepseek-harness"
DESK="$SB/Library/Application Support/@deepseek-ai/dsh-desktop"
mkdir -p "$D/sessions/--Users-test--/session-1" "$D/storages/session_projcache/sessions" "$D/attachments" \
    "$D/memories" "$D/memory" "$D/memory_stores" "$D/plugins/dsh-infinite-gen-n" "$D/skills/my-skill" \
    "$D/profiles/desktop" "$WS/default-workspace/proj1" "$WS/default-workspace/nested/proj2" "$WS/other-ws/p3" \
    "$DESK/Local Storage/leveldb" "$DESK/Session Storage" "$DESK/blob_storage" "$DESK/desktop" \
    "$WORK/external-code"
printf 'CHAT_SECRET\n' > "$D/sessions/--Users-test--/session-1/session.v4.jsonl"
printf 'PROJCACHE\n' > "$D/storages/session_projcache/sessions/index"
printf 'ATTACHMENT\n' > "$D/attachments/upload.bin"
printf 'LOCAL_MEMORY\n' > "$D/memories/note.md"
printf 'OTHER_MEMORY\n' > "$D/memory/note.md"
printf 'STORE_MEMORY\n' > "$D/memory_stores/store.db"
printf 'API_KEEP\n' > "$D/.credentials.yaml"
printf 'AGENTS_KEEP\n' > "$D/AGENTS.md"
printf 'CUA_PERMISSION_KEEP\n' > "$D/storages/cua_permissions_abc.json"
printf 'REMOTE_CONFIG_KEEP\n' > "$D/storages/remote_config_keep"
printf 'PLUGIN_KEEP\n' > "$D/plugins/dsh-infinite-gen-n/package.json"
printf 'SKILL_KEEP\n' > "$D/skills/my-skill/SKILL.md"
printf 'PROFILE_KEEP\n' > "$D/profiles/desktop/package.json"
printf 'PROJECT1\n' > "$WS/default-workspace/proj1/main.py"
printf 'PROJECT2\n' > "$WS/default-workspace/nested/proj2/main.py"
printf 'OTHERWS\n' > "$WS/other-ws/p3/main.py"
printf 'EXTERNAL_KEEP\n' > "$WORK/external-code/keep.py"
printf 'LOCALSTORAGE_CHAT\n' > "$DESK/Local Storage/leveldb/000001.log"
printf 'SESSION_STORAGE\n' > "$DESK/Session Storage/000001.log"
printf 'BLOB\n' > "$DESK/blob_storage/blob.bin"
printf 'SETTINGS_KEEP\n' > "$DESK/desktop/settings.json"
printf 'COOKIES_KEEP\n' > "$DESK/Cookies"
printf 'SPILL_OWNED\n' > "$TMPROOT/dsh-spill-own"
chmod 644 "$TMPROOT/dsh-spill-own"
python3 - "$SB" "$WORK" <<'PY'
import json, os, sys
sb, work = sys.argv[1], sys.argv[2]
home = os.path.join(sb, "home")
home = sb
ws = os.path.join(sb, "Documents", "deepseek-harness")
data = {"unit": {"name": "workspace", "version": 2}, "global": {"initialized": True}, "tables": {"workspaces": {
    # 默认工作区本身：由清空默认工作区覆盖
    "default": {"path": os.path.join(ws, "default-workspace"), "title": "default-workspace"},
    # 默认工作区内部子目录（真实存在的注册项）：以前删完会误报 not found 并返回失败
    "nested": {"path": os.path.join(ws, "default-workspace", "nested", "proj2"), "title": "proj2"},
    # 带 .. 的重复路径（对应 other-ws）：去重后不应误报
    "other_dup": {"path": os.path.join(ws, "..", "deepseek-harness", "other-ws", ""), "title": "other-ws"},
    # 根目录：只清子项，不应把 deepseek-harness 本身删掉
    "root": {"path": ws, "title": "root"},
    # 外部目录：只解除登记，原文件不能删
    "external": {"path": os.path.join(work, "external-code"), "title": "external-code"},
}}}
with open(os.path.join(sb, ".dsh", "storages", "workspace.json"), "w", encoding="utf-8") as fh:
    json.dump(data, fh, ensure_ascii=False)
PY

echo "== 预演不删任何内容 =="
clean_dsh_chats --dry-run --home "$D" > "$WORK/dry.out" 2>&1
check "预演返回成功" "[ $? -eq 0 ]"
check "预演列出待清理项与外部工作区提示" "grep -q '检测到' '$WORK/dry.out' && grep -q '仅从 DSH 列表移除、不删磁盘文件的外部工作区' '$WORK/dry.out'"
check "预演未删除聊天记录" "[ -f '$D/sessions/--Users-test--/session-1/session.v4.jsonl' ]"

echo "== 非交互未带 --yes 应拒绝执行 =="
clean_dsh_chats --home "$D" < /dev/null > "$WORK/noyes.out" 2>&1
check "未确认时返回非零且不删数据" "[ $? -ne 0 ] && [ -f '$D/sessions/--Users-test--/session-1/session.v4.jsonl' ]"

echo "== 正式执行清理 =="
clean_dsh_chats --yes --user "$(id -un)" --home "$D" > "$WORK/clean.out" 2>&1
CLEAN_RC=$?
check "清理命令返回成功（嵌套注册工作区不再误报失败）" "[ '$CLEAN_RC' -eq 0 ]"
check "清理输出没有失败项" "! grep -q '清理失败' '$WORK/clean.out' && grep -q '清理完成' '$WORK/clean.out'"
check "聊天会话、索引、附件、本机记忆全部清空" "[ -d '$D/sessions' ] && [ -z \"\$(ls -A '$D/sessions')\" ] && [ ! -e '$D/storages/session_projcache' ] && [ -d '$D/attachments' ] && [ -z \"\$(ls -A '$D/attachments')\" ] && [ ! -e '$D/memories' ] && [ ! -e '$D/memory' ] && [ ! -e '$D/memory_stores' ]"
check "临时输出缓存只清目标用户自己的 dsh-spill*" "[ ! -e '$TMPROOT/dsh-spill-own' ]"
check "默认工作区项目被清空但目录保留" "[ -d '$WS/default-workspace' ] && [ -z \"\$(ls -A '$WS/default-workspace')\" ]"
check "deepseek-harness 下其他工作区项目被清理、根目录保留" "[ -d '$WS' ] && [ ! -e '$WS/other-ws' ]"
check "工作区注册表已移除" "[ ! -e '$D/storages/workspace.json' ]"
check "外部原始代码目录未删除" "[ -f '$WORK/external-code/keep.py' ]"
check "API 凭证、AGENTS.md、控制电脑权限、插件、Skills、Profiles 严格保留" "[ -f '$D/.credentials.yaml' ] && [ -f '$D/AGENTS.md' ] && [ -f '$D/storages/cua_permissions_abc.json' ] && [ -f '$D/plugins/dsh-infinite-gen-n/package.json' ] && [ -f '$D/skills/my-skill/SKILL.md' ] && [ -f '$D/profiles/desktop/package.json' ]"
check "桌面端 Local/Session/blob 缓存清空，Cookies 与 settings.json 保留" "[ ! -e '$DESK/Local Storage' ] && [ ! -e '$DESK/Session Storage' ] && [ ! -e '$DESK/blob_storage' ] && [ -f '$DESK/Cookies' ] && [ -f '$DESK/desktop/settings.json' ]"

echo "== 已是干净状态时直接返回且不再报错 =="
clean_dsh_chats --dry-run --home "$D" > "$WORK/clean2.out" 2>&1
check "无内容可清返回成功并提示已是干净状态" "[ $? -eq 0 ] && grep -q '已是干净状态' '$WORK/clean2.out'"

echo "== --keep-workspace-files 只清会话/列表，保留项目文件 =="
mkdir -p "$D/sessions/w" "$WS/default-workspace/proj-keep"
printf 'CHAT2\n' > "$D/sessions/w/s.json"
printf 'KEEP_PROJECT_FILE\n' > "$WS/default-workspace/proj-keep/a.txt"
clean_dsh_chats --yes --keep-workspace-files --home "$D" > "$WORK/keep.out" 2>&1
check "保留工作区文件模式返回成功" "[ $? -eq 0 ]"
check "会话已清空且默认工作区项目文件仍在" "[ -d '$D/sessions' ] && [ -z \"\$(ls -A '$D/sessions')\" ] && [ -f '$WS/default-workspace/proj-keep/a.txt' ]"

echo "== 参数校验与危险路径拒绝 =="
clean_dsh_chats --user >/dev/null 2>&1; check "--user 缺值返回 2" "[ $? -eq 2 ]"
clean_dsh_chats --home >/dev/null 2>&1; check "--home 缺值返回 2" "[ $? -eq 2 ]"
clean_dsh_chats --dry-run --home / >/dev/null 2>&1; check "拒绝把根目录作为 DSH_HOME" "[ $? -ne 0 ]"
clean_dsh_chats --dry-run --home "$SB" >/dev/null 2>&1; check "拒绝把整个用户家目录作为 DSH_HOME" "[ $? -ne 0 ]"

echo ""
echo "=============================================="
printf '通过 %d 项，失败 %d 项\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
