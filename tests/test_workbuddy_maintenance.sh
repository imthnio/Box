#!/bin/bash
# WorkBuddy 维护功能回归：在 Box 隔离沙箱 ~/rootfs 中验证彻底卸载与历史清理，不触碰真实 WorkBuddy。
set -u

BOX_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE_FILE="$BOX_ROOT/install.sh"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/wbx-tests.XXXXXX")" || exit 1
WORK="$(cd "$WORK" && pwd -P)" || exit 1
ROOT="$WORK/rootfs"
export BOX_WORKBUDDY_TEST_ROOT="$ROOT"
export HOME="$ROOT/home"
mkdir -p "$HOME" "$ROOT/Applications" "$ROOT/Users/Shared" "$ROOT/tmp"
DDY_INFINITE_USER="$(id -un)" || exit 1
export DDY_INFINITE_USER
unset DDY_INFINITE_NO_RESTART DDY_INFINITE_NO_WATCHER DDY_INFINITE_WATCH_TICK 2>/dev/null || true

PASS=0
FAIL=0
cleanup_io() { :; }
trap 'if [ "${WBX_KEEP_WORK:-0}" = "1" ]; then echo "KEPT_WORK=$WORK"; else rm -rf "$WORK"; fi' EXIT
ok() { PASS=$((PASS + 1)); printf '  \033[32mPASS\033[0m %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf '  \033[31mFAIL\033[0m %s\n' "$1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1${3:+ -- $3}"; fi; }

bash -n "$SOURCE_FILE" || { echo "install.sh syntax error"; exit 1; }
# shellcheck source=/dev/null
source "$SOURCE_FILE"

echo "== 静态接线 =="
check "主菜单包含 16. 彻底卸载 WorkBuddy" "grep -q 'echo \"16\\. 彻底卸载 WorkBuddy\"' '$SOURCE_FILE'"
check "主菜单包含 17. 清理 WorkBuddy 历史项目" "grep -q 'echo \"17\\. 清理 WorkBuddy 历史项目\"' '$SOURCE_FILE'"
check "菜单 16/17 分别直连对应处理函数" "grep -q '^            16) purge_workbuddy_all' '$SOURCE_FILE' && grep -q '^            17) clean_workbuddy_history' '$SOURCE_FILE'"
check "命令分发 wb-uninstall 与 wb-clean" "grep -q '^        wb-uninstall|workbuddy-uninstall' '$SOURCE_FILE' && grep -q '^        wb-clean|workbuddy-clean' '$SOURCE_FILE'"
check "菜单提示范围已更新为 0-19" "grep -q '请选择 \\[0-19\\]' '$SOURCE_FILE'"

# 所有会退出/重启/动 LaunchAgent 的宿主操作换成记录桩；沙箱根使引擎只处理假文件。
CLOSE_CALLS=0
LAUNCH_CALLS=0
WATCH_REMOVE_CALLS=0
CLOSE_BROWSER_CALLS=0
ddy_close_workbuddy() { CLOSE_CALLS=$((CLOSE_CALLS + 1)); return 0; }
ddy_launch_workbuddy() { LAUNCH_CALLS=$((LAUNCH_CALLS + 1)); return 0; }
ddy_watch_remove() { WATCH_REMOVE_CALLS=$((WATCH_REMOVE_CALLS + 1)); return 0; }
wbx_close_browsers() { CLOSE_BROWSER_CALLS=$((CLOSE_BROWSER_CALLS + 1)); return 0; }

echo "== 构建隔离 WorkBuddy 全量痕迹夹具 =="
W="$HOME/.workbuddy"
mkdir -p "$W"/{projects/Users-test-WorkBuddy-demo,sessions,workspace/sessions/demo,file-history/demo,changes-detail/demo,changes-index,user-display,file-tree-manifests/trees,plans,memory,shell-snapshots,attachment-staging,editor-sdk-backup/editor-backups-v1,editor-sdk-static-cache,audit-log,logs/database,cache/conversation-product-spill,artifact-index,blobs/ab,knowledge-upload-tmp,app/data,app/attachment-staging,app/CodeCache,app/Crashpad/pending,app/cache/experts,app/session/Cache/Cache_Data,app/session/'Code Cache',app/session/GPUCache,app/session/DawnGraphiteCache,app/session/DawnWebGPUCache,app/session/'Shared Dictionary',app/session/'Session Storage',app/session/'Service Worker',app/session/blob_storage,app/session/'Local Storage'/leveldb,plugins,skills/my-skill,wb-patcher-guard,auth,storage/user-demo/global,user-demo-personal,appearance-resources/theme-demo}
printf 'SETTINGS_KEEP personal theme dark\n' > "$W/settings.json"
printf 'API_LOGIN_KEEP token-value\n' > "$W/auth/workbuddy-desktop.info"
printf 'API_FALLBACK_KEEP\n' > "$HOME/.workbuddy-key-fallback"
mkdir -p "$HOME/.workbuddy-key-fallback-dir"
printf 'FALLBACK_DIR_KEEP\n' > "$HOME/.workbuddy-key-fallback-dir/inner"
printf 'PREF_KEEP\n' > "$W/storage/user-demo/global/preferences.json"
printf 'SOUL_KEEP\n' > "$W/user-demo-personal/SOUL.md"
printf 'IDENTITY_KEEP\n' > "$W/user-demo-personal/IDENTITY.md"
printf 'USER_KEEP\n' > "$W/user-demo-personal/USER.md"
printf 'BOOTSTRAP_KEEP\n' > "$W/user-demo-personal/workspace-state.json"
printf 'ROOT_MEMORY_PATCHER_KEEP\n' > "$W/MEMORY.md"
printf 'PLUGIN_KEEP\n' > "$W/plugins/installed_plugins.json"
printf 'SKILL_KEEP\n' > "$W/skills/my-skill/SKILL.md"
printf 'GUARD_SCRIPT_KEEP\n' > "$W/wb-patcher-guard/wb_guard_hook.py"
printf 'APPEARANCE_KEEP\n' > "$W/appearance-resources/theme-demo/skin.css"
printf 'COOKIES_LOGIN_KEEP\n' > "$W/app/session/Cookies"
printf 'LOCAL_STORAGE_PREF_KEEP\n' > "$W/app/session/Local Storage/leveldb/KEEP"
printf 'SESSION_PREFS_KEEP\n' > "$W/app/session/Preferences"

# 历史/聊天/项目/缓存（应被菜单17清空）
printf '{"messages":["HISTORYSECRET_TOKEN_abc"]}\n' > "$W/projects/Users-test-WorkBuddy-demo/session.jsonl"
printf 'rollback history\n' > "$W/projects/Users-test-WorkBuddy-demo/session.file-rollback.ndjson"
printf 'session index history\n' > "$W/sessions/index.json"
printf 'workspace snapshot history\n' > "$W/workspace/sessions/demo/snapfile"
printf 'gc history\n' > "$W/workspace/sessions/gc_config.json"
printf 'file version history secret\n' > "$W/file-history/demo/a@v2"
printf 'change detail secret\n' > "$W/changes-detail/demo/cd_1.json"
printf '{"changes":["secret-change"]}\n' > "$W/changes-index/demo.json"
printf 'display history\n' > "$W/user-display/demo.json"
printf 'file-tree history\n' > "$W/file-tree-manifests/demo.json"
printf 'tree cache\n' > "$W/file-tree-manifests/trees/demo.json"
printf 'planned task history\n' > "$W/plans/demo.json"
printf 'MEMORY_FROM_CHAT_SHOULD_GO\n' > "$W/memory/account_memory.md"
printf 'MEMORY_BAK_SHOULD_GO\n' > "$W/memory/account_memory.md.bak"
printf 'shell snapshot\n' > "$W/shell-snapshots/demo"
printf 'attachment history\n' > "$W/attachment-staging/upload.bin"
printf 'editor backup\n' > "$W/editor-sdk-backup/editor-backups-v1/demo.bak"
printf 'editor cache\n' > "$W/editor-sdk-static-cache/demo.cache"
printf 'audit chat event\n' > "$W/audit-log/2026-12-19.jsonl"
printf 'audit state history\n' > "$W/audit-log/state.json"
printf 'chat log secret\n' > "$W/logs/main.log"
printf 'daemon log secret\n' > "$W/logs/daemon.log"
printf 'log rotating\n' > "$W/logs/database/db.log"
printf 'conversation cache secret\n' > "$W/cache/conversation-product-spill/x.json"
printf 'account product cache\n' > "$W/cache/acc-product-config.json"
printf '{"items":[{"id":"chat-history-secret"}]}\n' > "$W/109d5399-5b7e-4cf4-91c9-500705d782b6-sidebar-placeholder"
rm -f "$W/109d5399-5b7e-4cf4-91c9-500705d782b6-sidebar-placeholder"
mkdir -p "$W/109d5399-5b7e-4cf4-91c9-500705d782b6"
printf '{"items":[{"id":"chat-history-secret"}]}\n' > "$W/109d5399-5b7e-4cf4-91c9-500705d782b6/sidebar-list-snapshot.json"
printf '{"sessions":["expert-history-secret"]}\n' > "$W/app/data/expert-history.json"
printf '{"artifacts":[{"name":"old-chat-artifact-secret"}]}\n' > "$W/artifact-index/old-session.json"
printf 'OLD_BLOB_IMAGE_SECRET\n' > "$W/blobs/ab/abcdef"
printf 'upload tmp secret\n' > "$W/knowledge-upload-tmp/upload.tmp"
printf 'staged attachment secret\n' > "$W/app/attachment-staging/upload.tmp"
printf 'code cache byte\n' > "$W/app/CodeCache/cache.bin"
printf 'client cache\n' > "$W/app/cache/experts/metadata.json"
for name in "Cache/Cache_Data/a" "Code Cache/b" "GPUCache/c" "DawnGraphiteCache/d" "DawnWebGPUCache/e" "Shared Dictionary/f" "Session Storage/g" "Service Worker/h" "blob_storage/i"; do
    printf 'cache-or-session-secret\n' > "$W/app/session/$name"
done
printf 'crash minidump secret\n' > "$W/app/Crashpad/pending/dump.dmp"

# 默认工作区（应被清理，根目录保留为空）与外部原始项目（仅解登记，绝不能删）
mkdir -p "$HOME/WorkBuddy/2026-12-19-demo" "$HOME/WorkBuddy/Claw"
printf 'GENERATED_PROJECT_SHOULD_GO\n' > "$HOME/WorkBuddy/2026-12-19-demo/output.txt"
printf 'CLAW_PROJECT_SHOULD_GO\n' > "$HOME/WorkBuddy/Claw/private.txt"
mkdir -p "$ROOT/external-mycode"
printf 'EXTERNAL_USER_CODE_KEEP\n' > "$ROOT/external-mycode/keep.txt"
printf 'UNRELATED_HOME_FILE_KEEP\n' > "$HOME/notes.txt"

# SQLite 夹具：历史表 + 必须保留的个性化/技能/自动化定义表。
python3 - "$W/workbuddy.db" "$HOME/WorkBuddy/2026-12-19-demo" "$ROOT/external-mycode" <<'PY'
import sqlite3, sys
db, managed_ws, external_ws = sys.argv[1:]
conn = sqlite3.connect(db)
conn.executescript('''
PRAGMA journal_mode=WAL;
CREATE TABLE sessions(id TEXT PRIMARY KEY, cwd TEXT, user_id TEXT, title TEXT);
CREATE TABLE session_usage(session_id TEXT PRIMARY KEY, used INTEGER);
CREATE TABLE session_turn_interruptions(session_id TEXT, request_id TEXT);
CREATE TABLE session_model_switch_events(id TEXT PRIMARY KEY, session_id TEXT);
CREATE TABLE workspaces(path TEXT PRIMARY KEY, last_opened_at INTEGER);
CREATE TABLE spaces(id TEXT PRIMARY KEY, name TEXT);
CREATE TABLE space_folders(space_id TEXT, path TEXT);
CREATE TABLE space_library_folders(space_id TEXT, node_id TEXT);
CREATE TABLE automations(id TEXT PRIMARY KEY, name TEXT, prompt TEXT);
CREATE TABLE automation_runs(thread_id TEXT PRIMARY KEY, automation_id TEXT, thread_title TEXT);
CREATE TABLE automation_runtime_state(automation_id TEXT PRIMARY KEY, running_conversation_id TEXT);
CREATE TABLE automation_delivery_outbox(id TEXT PRIMARY KEY, automation_id TEXT);
CREATE TABLE buddy_snapshots(snapshot_id TEXT PRIMARY KEY, config_json TEXT);
CREATE TABLE local_skills(file_path TEXT PRIMARY KEY, name TEXT);
CREATE TABLE skill_sync_meta(key TEXT PRIMARY KEY, value TEXT);
CREATE TABLE workspace_trust_decisions(workspace_key TEXT PRIMARY KEY, decision TEXT);
CREATE TABLE migration_meta(key TEXT PRIMARY KEY, value TEXT);
''')
conn.executemany('INSERT INTO sessions VALUES (?,?,?,?)', [('sess-1', managed_ws, 'u1', 'HISTORYSECRET_TOKEN_abc'), ('sess-2', external_ws, 'u1', 'Second secret chat title')])
conn.execute("INSERT INTO session_usage VALUES ('sess-1', 1234)")
conn.execute("INSERT INTO session_turn_interruptions VALUES ('sess-1','r1')")
conn.execute("INSERT INTO session_model_switch_events VALUES ('e1','sess-1')")
conn.executemany('INSERT INTO workspaces VALUES (?,?)', [(managed_ws, 100), (external_ws, 200)])
conn.execute("INSERT INTO spaces VALUES ('space-1','My Historical Project')")
conn.execute("INSERT INTO space_folders VALUES ('space-1', ?)", (managed_ws,))
conn.execute("INSERT INTO space_library_folders VALUES ('space-1','node-1')")
conn.execute("INSERT INTO automations VALUES ('auto-1','daily-report','keep automation definition')")
conn.execute("INSERT INTO automation_runs VALUES ('thread-1','auto-1','secret automation run')")
conn.execute("INSERT INTO automation_runtime_state VALUES ('auto-1','secret-running-chat')")
conn.execute("INSERT INTO automation_delivery_outbox VALUES ('out-1','auto-1')")
conn.execute("INSERT INTO buddy_snapshots VALUES ('snap-1','secret snapshot body')")
conn.execute("INSERT INTO local_skills VALUES ('/skills/my-skill','my-skill')")
conn.execute("INSERT INTO skill_sync_meta VALUES ('last-sync','keep-skill-meta')")
conn.execute("INSERT INTO workspace_trust_decisions VALUES ('/some/path','trusted')")
conn.execute("INSERT INTO migration_meta VALUES ('schema','keep-migration')")
conn.commit()
conn.close()
PY
# 保留一份对照副本（在沙箱 WORK 中）
mkdir -p "$WORK/before"
cp -p "$W/settings.json" "$WORK/before/settings.json"
cp -p "$W/auth/workbuddy-desktop.info" "$WORK/before/auth.info"
cp -p "$W/storage/user-demo/global/preferences.json" "$WORK/before/preferences.json"
cp -p "$W/user-demo-personal/SOUL.md" "$WORK/before/SOUL.md"
cp -p "$W/wb-patcher-guard/wb_guard_hook.py" "$WORK/before/guard.py"

# macOS Library 用户级痕迹，以及其它不相关应用（必须保留）。
mkdir -p "$HOME/Library/Application Support/com.tencent.workbuddy.mac" "$HOME/Library/Application Support/WorkBuddyPatcher/backups/demo" "$HOME/Library/Application Support/WorkBuddy" "$HOME/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments" "$HOME/Library/Caches/com.tencent.workbuddy.mac" "$HOME/Library/HTTPStorages/com.tencent.workbuddy.mac" "$HOME/Library/WebKit/com.tencent.workbuddy.mac" "$HOME/Library/Containers/com.tencent.workbuddy.mac.WechatShare" "$HOME/Library/Application Scripts/com.tencent.workbuddy.mac.WechatShare" "$HOME/Library/Preferences" "$HOME/Library/Logs/WorkBuddy" "$HOME/Library/Saved Application State/com.tencent.workbuddy.mac.savedState" "$HOME/Library/LaunchAgents" "$ROOT/Applications/Other.app/Contents" "$ROOT/Applications/WorkBuddy.app/Contents" "$HOME/Applications/WorkBuddy AI.app/Contents" "$HOME/.Trash/WorkBuddy.app/Contents" "$HOME/.local/share/fuwuqi/ddy-infinite-n" "$HOME/.local/state/fuwuqi/ddy-infinite-n" "$ROOT/tmp/workbuddy-sandbox-center-123"
printf 'app support\n' > "$HOME/Library/Application Support/com.tencent.workbuddy.mac/data.bin"
printf 'patcher backup\n' > "$HOME/Library/Application Support/WorkBuddyPatcher/backups/demo/bak.tpl"
printf 'support\n' > "$HOME/Library/Application Support/WorkBuddy/data.bin"
printf 'sfl recent\n' > "$HOME/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments/com.tencent.workbuddy.mac.sfl4"
printf 'cache\n' > "$HOME/Library/Caches/com.tencent.workbuddy.mac/cache.bin"
printf 'http\n' > "$HOME/Library/HTTPStorages/com.tencent.workbuddy.mac/storage.bin"
printf 'webkit\n' > "$HOME/Library/WebKit/com.tencent.workbuddy.mac/data.bin"
printf 'container\n' > "$HOME/Library/Containers/com.tencent.workbuddy.mac.WechatShare/data.bin"
printf 'script\n' > "$HOME/Library/Application Scripts/com.tencent.workbuddy.mac.WechatShare/run.sh"
printf 'PREFERENCE_KEEP_FOR_CLEAN_HISTORY\n' > "$HOME/Library/Preferences/com.tencent.workbuddy.mac.plist"
printf 'log\n' > "$HOME/Library/Logs/WorkBuddy/main.log"
printf 'state\n' > "$HOME/Library/Saved Application State/com.tencent.workbuddy.mac.savedState/window.json"
printf 'launch plist\n' > "$HOME/Library/LaunchAgents/com.fuwuqi.ddy-infinite-n.plist"
printf 'UNRELATED_PREFS_KEEP\n' > "$HOME/Library/Preferences/com.apple.unrelated.plist"
printf 'APP_BUNDLE\n' > "$ROOT/Applications/WorkBuddy.app/Contents/Info.plist"
printf 'OTHER_APP_KEEP\n' > "$ROOT/Applications/Other.app/Contents/keep.txt"
printf 'AI_APP_BUNDLE\n' > "$HOME/Applications/WorkBuddy AI.app/Contents/Info.plist"
printf 'TRASHED_WORKBUDDY\n' > "$HOME/.Trash/WorkBuddy.app/Contents/Info.plist"
printf 'DDY_CACHE_SHOULD_GO_ON_UNINSTALL\n' > "$HOME/.local/share/fuwuqi/ddy-infinite-n/cache.bin"
printf 'DDY_STATE_SHOULD_GO_ON_UNINSTALL\n' > "$HOME/.local/state/fuwuqi/ddy-infinite-n/state"
printf 'TEMP_WORKBUDDY_SOCKET_SHOULD_GO\n' > "$ROOT/tmp/workbuddy-sandbox-center-123/sock"
# macOS WebKit 为 WorkBuddy 创建的沙箱临时目录（命名不是 *workbuddy 开头，而是 com.apple.WebKit.*+bundle-id）
mkdir -p "$ROOT/tmp/com.apple.WebKit.WebContent+com.tencent.workbuddy.mac" "$ROOT/tmp/com.apple.WebKit.GPU+com.tencent.workbuddy.mac" "$ROOT/tmp/com.apple.WebKit.Networking+com.tencent.workbuddy.mac" "$ROOT/tmp/com.tencent.workbuddy.mac"
printf 'WEBKIT_TEMP_SHOULD_GO\n' > "$ROOT/tmp/com.apple.WebKit.WebContent+com.tencent.workbuddy.mac/data"
printf 'WEBKIT_GPU_TEMP_SHOULD_GO\n' > "$ROOT/tmp/com.apple.WebKit.GPU+com.tencent.workbuddy.mac/data"
printf 'WEBKIT_NET_TEMP_SHOULD_GO\n' > "$ROOT/tmp/com.apple.WebKit.Networking+com.tencent.workbuddy.mac/data"
printf 'BUNDLE_TEMP_SHOULD_GO\n' > "$ROOT/tmp/com.tencent.workbuddy.mac/state"
printf 'UNRELATED_TEMP_KEEP\n' > "$ROOT/tmp/keep.tmp"
printf 'SYSTEM_SHARED_WORKBUDDY_SHOULD_GO\n' > "$ROOT/Users/Shared/WorkBuddyCrash.log"
printf 'SYSTEM_SHARED_UNRELATED_KEEP\n' > "$ROOT/Users/Shared/unrelated.log"
printf 'SFL_KEEP_FOR_CLEAN_HISTORY\n' > "$HOME/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments/com.tencent.workbuddy.mac.sfl4"

# WorkBuddy AI 真实登录态残留（回归：重装后自动登回旧账号）：
# 内置 CodeBuddy CLI/守护进程把账号资料与加密后的 access/refresh token 写在 CodeBuddyExtension 下，
# 把会话/本地存储/日志写在 ~/.codebuddy 下，这两处目录名都不含独立的 workbuddy 前缀。
mkdir -p "$HOME/Library/Application Support/CodeBuddyExtension/Data/Public/auth" \
         "$HOME/Library/Application Support/CodeBuddyExtension/Data/Public/security" \
         "$HOME/Library/Application Support/CodeBuddyExtension/Logs" \
         "$HOME/Library/Application Support/CrashReporter" \
         "$HOME/Library/Logs/CodeBuddy" \
         "$HOME/.codebuddy/local_storage" "$HOME/.codebuddy/projects/Users-test-demo" "$HOME/.codebuddy/logs/2026-12-20"
printf 'ACCOUNT_CREDENTIAL_SHOULD_GO accessToken refreshToken uid\n' > "$HOME/Library/Application Support/CodeBuddyExtension/Data/Public/auth/workbuddy-desktop-ai.info"
printf 'LOGOUT_ORIGIN_SHOULD_GO\n' > "$HOME/Library/Application Support/CodeBuddyExtension/Data/Public/auth/workbuddy-desktop-ai.info.logout-origin.json"
printf 'OBSERVATION_SHOULD_GO\n' > "$HOME/Library/Application Support/CodeBuddyExtension/Data/Public/auth/workbuddy-desktop-ai.info.4e3ccffb96908f46.observation.json"
printf '{"version":1,"entries":[],"recoveries":[{"resourceId":"auth/workbuddy-desktop-ai.info","adapter":"credential-fields"}]}\n' > "$HOME/Library/Application Support/CodeBuddyExtension/Data/Public/security/at-rest-failures-v1.json"
printf 'EXT_LOGS_SHOULD_GO\n' > "$HOME/Library/Application Support/CodeBuddyExtension/Logs/main.log"
printf 'CODEBUDDY_LOG_SHOULD_GO\n' > "$HOME/Library/Logs/CodeBuddy/main.log"
printf 'CRASH_PLIST_SHOULD_GO\n' > "$HOME/Library/Application Support/CrashReporter/WorkBuddy Computer Use_00000000-0000-0000-0000-000000000000.plist"
printf 'OTHER_CRASH_PLIST_KEEP\n' > "$HOME/Library/Application Support/CrashReporter/UnrelatedApp_00000000.plist"
printf 'CODEBUDDY_LOCALSTORAGE_SHOULD_GO\n' > "$HOME/.codebuddy/local_storage/entry_abc.info"
printf 'CODEBUDDY_SESSION_SHOULD_GO\n' > "$HOME/.codebuddy/projects/Users-test-demo/session.json"
printf 'CODEBUDDY_CLI_LOG_SHOULD_GO\n' > "$HOME/.codebuddy/logs/2026-12-20/default-workspace.log"
printf 'CODEBUDDY_SETTINGS_SHOULD_GO\n' > "$HOME/.codebuddy/settings.json"
# WorkBuddy 退出后留在 /tmp 的 Unix 域套接字（非普通文件、非目录、非符号链接）
python3 - "$ROOT/tmp/WorkBuddy.sock" <<'PYSOCK'
import socket, sys
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.bind(sys.argv[1])
s.close()
PYSOCK

echo "== 菜单17 历史清理：只读预演 =="
clean_workbuddy_history --dry-run > "$WORK/history-dry.out" 2>&1
HD_RC=$?
check "历史清理 --dry-run 返回成功" "[ '$HD_RC' -eq 0 ]" "rc=$HD_RC"
check "预演列出会话/项目/日志/缓存类别" "grep -q '会话记录与项目对话' '$WORK/history-dry.out' && grep -q 'operation\|审计日志' '$WORK/history-dry.out' && grep -q '运行/会话日志' '$WORK/history-dry.out'"
check "预演列出历史会话产物索引与附件缓存" "grep -q '历史会话产物索引' '$WORK/history-dry.out' && grep -q '历史会话附件/图片缓存' '$WORK/history-dry.out'"
check "预演列出 SQLite 历史表行数" "grep -q 'sessions: 2 行' '$WORK/history-dry.out' && grep -q 'workspaces: 2 行' '$WORK/history-dry.out' && grep -q 'automation_runs: 1 行' '$WORK/history-dry.out'"
check "预演列出默认工作区历史项目" "grep -q 'WorkBuddy 默认工作区里的项目文件' '$WORK/history-dry.out'"
check "预演列出外部目录但声明不删" "grep -q '不会删除的外部目录' '$WORK/history-dry.out' && grep -q '$ROOT/external-mycode' '$WORK/history-dry.out'"
check "预演不关闭客户端、不launch、不改任何文件" "[ '$CLOSE_CALLS' -eq 0 ] && [ '$LAUNCH_CALLS' -eq 0 ] && grep -q 'HISTORYSECRET_TOKEN_abc' '$W/projects/Users-test-WorkBuddy-demo/session.jsonl' && cmp -s '$W/settings.json' '$WORK/before/settings.json' && [ -f '$HOME/WorkBuddy/2026-12-19-demo/output.txt' ]"
clean_workbuddy_history --dry-run --keep-workspace-files > "$WORK/history-dry-keep.out" 2>&1
check "--keep-workspace-files 预演不列默认工作区项目" "! grep -q 'WorkBuddy 默认工作区里的项目文件' '$WORK/history-dry-keep.out' && grep -q '会话记录与项目对话' '$WORK/history-dry-keep.out'"
clean_workbuddy_history </dev/null > "$WORK/history-notty.out" 2>&1
check "非交互且未 --yes 时拒绝清理，数据未动" "[ $? -ne 0 ] && grep -q '需要交互确认' '$WORK/history-notty.out' && [ -f '$W/projects/Users-test-WorkBuddy-demo/session.jsonl' ]"

echo "== 菜单17 历史清理：正式执行（保留设置/API/补丁） =="
clean_workbuddy_history --yes --no-restart > "$WORK/history-clean.out" 2>&1
HC_RC=$?
check "历史清理执行返回成功" "[ '$HC_RC' -eq 0 ]" "rc=$HC_RC"
check "清理前自动关闭 WorkBuddy，--no-restart 不启动" "[ '$CLOSE_CALLS' -eq 1 ] && [ '$LAUNCH_CALLS' -eq 0 ]"
check "输出完成摘要与严格保留说明" "grep -q '历史清理完成' '$WORK/history-clean.out' && grep -q '已保留：WorkBuddy 应用' '$WORK/history-clean.out'"
for rel in projects sessions workspace file-history changes-detail changes-index user-display file-tree-manifests plans memory shell-snapshots attachment-staging editor-sdk-backup editor-sdk-static-cache audit-log logs cache artifact-index blobs knowledge-upload-tmp app/attachment-staging app/CodeCache app/Crashpad app/cache 'app/session/Cache' 'app/session/Code Cache' 'app/session/GPUCache' 'app/session/DawnGraphiteCache' 'app/session/DawnWebGPUCache' 'app/session/Shared Dictionary' 'app/session/Session Storage' 'app/session/blob_storage' 'app/session/Service Worker'; do
    if [ -d "$W/$rel" ] && [ -z "$(find "$W/$rel" -mindepth 1 -print -quit 2>/dev/null)" ]; then
        PASS=$((PASS + 1))
    else
        bad "历史目录未清空: $rel"
    fi
done
ok "所有会话/项目/日志/缓存目录已清空（目录保留）"
check "侧边栏列表快照与 expert-history 已删除" "[ ! -e '$W/109d5399-5b7e-4cf4-91c9-500705d782b6/sidebar-list-snapshot.json' ] && [ ! -e '$W/app/data/expert-history.json' ]"
check "历史会话产物索引 artifact-index、附件缓存 blobs、上传临时文件已清空" "[ -z \"\$(find '$W/artifact-index' '$W/blobs' '$W/knowledge-upload-tmp' -mindepth 1 -print -quit 2>/dev/null)\" ]"
check "默认工作区项目文件已清空且根目录保留为空" "[ -d '$HOME/WorkBuddy' ] && [ -z \"\$(find '$HOME/WorkBuddy' -mindepth 1 -print -quit)\" ]"
check "外部原始代码目录未被删除" "grep -q 'EXTERNAL_USER_CODE_KEEP' '$ROOT/external-mycode/keep.txt'"
check "settings.json 逐字节保留" "cmp -s '$W/settings.json' '$WORK/before/settings.json'"
check "API/登录 auth 文件逐字节保留" "cmp -s '$W/auth/workbuddy-desktop.info' '$WORK/before/auth.info'"
check "个性化偏好 preferences.json 逐字节保留" "cmp -s '$W/storage/user-demo/global/preferences.json' '$WORK/before/preferences.json'"
check "SOUL.md 与 wb-patcher-guard 脚本逐字节保留" "cmp -s '$W/user-demo-personal/SOUL.md' '$WORK/before/SOUL.md' && cmp -s '$W/wb-patcher-guard/wb_guard_hook.py' '$WORK/before/guard.py'"
check "IDENTITY/USER/workspace-state/根 MEMORY/插件/Skills/外观/Cookies/LocalStorage/Preferences 保留" "[ -s '$W/user-demo-personal/IDENTITY.md' ] && [ -s '$W/user-demo-personal/USER.md' ] && [ -s '$W/user-demo-personal/workspace-state.json' ] && [ -s '$W/MEMORY.md' ] && [ -s '$W/plugins/installed_plugins.json' ] && [ -s '$W/skills/my-skill/SKILL.md' ] && [ -s '$W/appearance-resources/theme-demo/skin.css' ] && grep -q 'COOKIES_LOGIN_KEEP' '$W/app/session/Cookies' && grep -q 'LOCAL_STORAGE_PREF_KEEP' '$W/app/session/Local Storage/leveldb/KEEP' && grep -q 'SESSION_PREFS_KEEP' '$W/app/session/Preferences'"
check "系统 Library 偏好、WorkBuddyPatcher 备份与应用本体在历史清理后仍保留" "grep -q 'PREFERENCE_KEEP' '$HOME/Library/Preferences/com.tencent.workbuddy.mac.plist' && grep -q 'patcher backup' '$HOME/Library/Application Support/WorkBuddyPatcher/backups/demo/bak.tpl' && [ -s '$ROOT/Applications/WorkBuddy.app/Contents/Info.plist' ]"
check "Workbuddy开启无限N 自身的徽标/缓存/状态在历史清理后保留" "grep -q 'DDY_CACHE_SHOULD_GO' '$HOME/.local/share/fuwuqi/ddy-infinite-n/cache.bin' && grep -q 'DDY_STATE_SHOULD_GO' '$HOME/.local/state/fuwuqi/ddy-infinite-n/state'"
python3 - "$W/workbuddy.db" <<'PY' > "$WORK/db-after-history.txt"
import sqlite3, sys
conn = sqlite3.connect(sys.argv[1])
for t in ('sessions','session_usage','session_turn_interruptions','session_model_switch_events','workspaces','spaces','space_folders','space_library_folders','automation_runs','automation_runtime_state','automation_delivery_outbox','buddy_snapshots'):
    print(t, conn.execute(f'SELECT count(*) FROM {t}').fetchone()[0])
for t in ('automations','local_skills','skill_sync_meta','workspace_trust_decisions','migration_meta'):
    print('KEEP', t, conn.execute(f'SELECT count(*) FROM {t}').fetchone()[0])
print('INTEGRITY', conn.execute('PRAGMA quick_check').fetchone()[0])
conn.close()
PY
check "SQLite 12 张历史表全部清空" "[ \"\$(awk '\$1!=\"KEEP\" && \$1!=\"INTEGRITY\" {print \$2}' '$WORK/db-after-history.txt' | sort -u)\" = '0' ]" "$(cat "$WORK/db-after-history.txt" | tr '\n' ' ')"
check "SQLite 自动化定义/本地技能/技能同步/工作区信任/迁移元数据完整保留" "grep -q '^KEEP automations 1$' '$WORK/db-after-history.txt' && grep -q '^KEEP local_skills 1$' '$WORK/db-after-history.txt' && grep -q '^KEEP skill_sync_meta 1$' '$WORK/db-after-history.txt' && grep -q '^KEEP workspace_trust_decisions 1$' '$WORK/db-after-history.txt' && grep -q '^KEEP migration_meta 1$' '$WORK/db-after-history.txt'"
check "SQLite quick_check=ok 且已 VACUUM/安全删除聊天文本不残留" "grep -q '^INTEGRITY ok$' '$WORK/db-after-history.txt' && ! grep -a -q 'HISTORYSECRET_TOKEN_abc\|secret automation run\|secret snapshot body' '$W/workbuddy.db' && ! grep -a -q 'HISTORYSECRET_TOKEN_abc' '$W/workbuddy.db-wal' 2>/dev/null"
CLOSE_BEFORE=$CLOSE_CALLS
clean_workbuddy_history --yes --no-restart > "$WORK/history-clean-again.out" 2>&1
check "再次清理判定已是干净状态、幂等且不再关闭客户端" "[ $? -eq 0 ] && grep -q '当前已是.*干净状态' '$WORK/history-clean-again.out' && [ '$CLOSE_CALLS' -eq '$CLOSE_BEFORE' ]"

echo "== 菜单17：数据库被占用时的重试与 VACUUM 容错 =="
# 回归：WorkBuddy 退出瞬间/后台收尾时数据库可能仍被短暂占用，旧版只尝试一次，
# 会报 database is locked 并留下“文件已清、历史列表还在”的半成品状态。
wbx_make_engine > "$WORK/engine_hist.py" || bad "导出历史清理引擎失败"
python3 - "$WORK/engine_hist.py" "$WORK/hist-lock-home" > "$WORK/hist-db-lock.out" 2>&1 <<'PYHLOCK'
import importlib.util
import sqlite3
import subprocess
import sys
import time
from pathlib import Path

engine, home = sys.argv[1:3]
home = Path(home)
w = home / ".workbuddy"
w.mkdir(parents=True, exist_ok=True)
db = w / "workbuddy.db"
conn = sqlite3.connect(str(db))
conn.execute("PRAGMA journal_mode=WAL")
conn.executescript('''
CREATE TABLE sessions(id TEXT PRIMARY KEY, cwd TEXT);
CREATE TABLE workspaces(path TEXT PRIMARY KEY, last_opened_at INTEGER);
''')
conn.execute("INSERT INTO sessions VALUES ('s-old', '/tmp/old')")
conn.execute("INSERT INTO workspaces VALUES ('/tmp/old', 1)")
conn.commit()
conn.close()

spec = importlib.util.spec_from_file_location("wbx_hist_engine", engine)
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)

# 子进程持有写锁约 5 秒，模拟 WorkBuddy 尚未完全退出/后台仍在收尾
holder = subprocess.Popen([sys.executable, "-c", (
    "import sqlite3, sys, time\n"
    "c = sqlite3.connect(sys.argv[1], timeout=10)\n"
    "c.execute('BEGIN IMMEDIATE')\n"
    "c.execute(\"DELETE FROM sessions\")\n"
    "time.sleep(5)\n"
    "c.rollback(); c.close()\n"
), str(db)])
time.sleep(0.4)
t0 = time.time()
ok, errs, before = m.clean_history_db(db)
elapsed = time.time() - t0
holder.wait()
c = sqlite3.connect(str(db))
left = (c.execute("SELECT count(*) FROM sessions").fetchone()[0], c.execute("SELECT count(*) FROM workspaces").fetchone()[0])
c.close()
print("LOCK_RESULT", ok, before, len(errs), left[0] == 0 and left[1] == 0)
print("LOCK_RETRIED", elapsed >= 3.0)

# VACUUM 容错：让 VACUUM 抛 database is locked；历史表已清空、quick_check=ok 时应判定成功并给出提示
vdb = w / "vacuum.db"
vc = sqlite3.connect(str(vdb))
vc.execute("PRAGMA journal_mode=WAL")
vc.executescript('''
CREATE TABLE sessions(id TEXT PRIMARY KEY, cwd TEXT);
''')
vc.execute("INSERT INTO sessions VALUES ('v-old', '/tmp/v')")
vc.commit()
vc.close()

class VacuumFailConn:
    def __init__(self, real):
        self._real = real
    def execute(self, sql, *a, **k):
        if str(sql).strip().upper().startswith("VACUUM"):
            raise sqlite3.OperationalError("database is locked")
        return self._real.execute(sql, *a, **k)
    def __getattr__(self, name):
        return getattr(self._real, name)

orig_connect = m.sqlite3.connect
def fake_connect(*a, **k):
    real = orig_connect(*a, **k)
    if a and str(a[0]) == str(vdb):
        return VacuumFailConn(real)
    return real

m.sqlite3.connect = fake_connect
try:
    ok2, errs2, before2 = m.clean_history_db(vdb)
finally:
    m.sqlite3.connect = orig_connect
c = sqlite3.connect(str(vdb))
left2 = c.execute("SELECT count(*) FROM sessions").fetchone()[0]
c.close()
print("VACUUM_FAIL_RESULT", ok2, before2, left2, len(errs2), any("VACUUM" in e for e in errs2))
PYHLOCK
check "数据库被占用时自动重试并最终清空历史表" "grep -q '^LOCK_RESULT True 2 0 True$' '$WORK/hist-db-lock.out' && grep -q '^LOCK_RETRIED True$' '$WORK/hist-db-lock.out'" "$(cat '$WORK/hist-db-lock.out' | tr '\n' ' ')"
check "VACUUM 失败不误报整体失败：表已清空仍返回成功并带提示" "grep -q '^VACUUM_FAIL_RESULT True 1 0 1 True$' '$WORK/hist-db-lock.out'"

echo "== 菜单17：内部运行拦截与帮助 =="
check "测试沙箱不触发内部环境拦截（wbx_in_workbuddy_context 返回非 0）" "! wbx_in_workbuddy_context"
check "内部环境拦截函数已接线到正式清理入口" "grep -q 'wbx_in_workbuddy_context' '$SOURCE_FILE' && grep -q 'WorkBuddy 客户端内部的终端/会话' '$SOURCE_FILE'"
check "清理帮助补充 artifact-index/blobs 与系统终端提示" "grep -q 'artifact-index 历史会话产物索引' '$SOURCE_FILE' && grep -q '系统「终端」' '$SOURCE_FILE'"

echo "== 构建菜单16 新增夹具：已安装 CLI/扩展/系统安装目录/Shell 密钥/浏览器网页账号 =="
# A) 已安装的 WorkBuddy CLI、全局 npm 包、编辑器扩展、Homebrew 与系统安装目录
mkdir -p "$HOME/.local/bin" "$HOME/.bun/bin" "$HOME/.npm-global/lib/node_modules/workbuddy-cli/bin" \
  "$HOME/.npm-global/lib/node_modules/@workbuddy/cli/bin" "$HOME/.npm-global/lib/node_modules/unrelated-tool" \
  "$HOME/.vscode/extensions/tencent.workbuddy-ai-1.2.3" "$HOME/.vscode/extensions/other.ext-9.9.9" \
  "$ROOT/opt/homebrew/Caskroom/workbuddy/1.0.0" "$ROOT/opt/homebrew/Caskroom/other-cask/1.0" \
  "$ROOT/usr/local/lib/node_modules/@tencent-ai/workbuddy-cloud-sdk" "$ROOT/usr/local/bin" "$ROOT/opt/WorkBuddy"
printf '#!/usr/bin/env node\n// workbuddy-cli entry\n' > "$HOME/.local/bin/workbuddy"; chmod +x "$HOME/.local/bin/workbuddy"
printf '#!/bin/sh\nexec workbuddy "$@"\n' > "$HOME/.local/bin/wb"; chmod +x "$HOME/.local/bin/wb"
printf 'UNRELATED_WB_KEEP\n' > "$HOME/.local/bin/wb-unrelated"; chmod +x "$HOME/.local/bin/wb-unrelated"
printf 'WB_CLI_SOURCE_SHOULD_GO\n' > "$HOME/.npm-global/lib/node_modules/workbuddy-cli/bin/workbuddy.mjs"
printf 'WB_SCOPE_CLI_SHOULD_GO\n' > "$HOME/.npm-global/lib/node_modules/@workbuddy/cli/bin/wb"
printf 'UNRELATED_NPM_KEEP\n' > "$HOME/.npm-global/lib/node_modules/unrelated-tool/index.js"
printf 'EXT_WORKBUDDY_SHOULD_GO\n' > "$HOME/.vscode/extensions/tencent.workbuddy-ai-1.2.3/extension.js"
printf 'EXT_OTHER_KEEP\n' > "$HOME/.vscode/extensions/other.ext-9.9.9/extension.js"
printf 'BREW_CASK_SHOULD_GO\n' > "$ROOT/opt/homebrew/Caskroom/workbuddy/1.0.0/app"
printf 'BREW_OTHER_KEEP\n' > "$ROOT/opt/homebrew/Caskroom/other-cask/1.0/app"
printf 'TENCENT_SDK_SHOULD_GO\n' > "$ROOT/usr/local/lib/node_modules/@tencent-ai/workbuddy-cloud-sdk/index.js"
printf '#!/bin/sh\necho workbuddy\n' > "$ROOT/usr/local/bin/workbuddy"; chmod +x "$ROOT/usr/local/bin/workbuddy"
printf 'SYSTEM_OPT_SHOULD_GO\n' > "$ROOT/opt/WorkBuddy/main.js"
printf 'BUN_BIN_SHOULD_GO\n' > "$HOME/.bun/bin/workbuddy"; chmod +x "$HOME/.bun/bin/workbuddy"

# B) Shell 配置中的 WorkBuddy API 密钥与环境变量（应删除命中行、保留其他行、不留含密钥备份）
cat > "$HOME/.zshrc" <<'ZSHRC'
export PATH="/opt/other/bin:$PATH"
export WORKBUDDY_API_KEY="wb-secret-key-should-go"
export WORKBUDDY_SHOW_REASONING=1
export UNRELATED_API_KEY="keep-me"
alias ll='ls -la'
ZSHRC
printf 'export WBX_SESSION_TOKEN=wbx-secret-should-go\nexport EDITOR=vim\n' > "$HOME/.bashrc"

# C/D/E) 浏览器夹具：Chrome / Firefox / Safari（含其它网站数据，必须完整保留）
python3 - "$HOME" <<'PYFIXBROWSER'
import json, plistlib, sqlite3, sys
from pathlib import Path

home = Path(sys.argv[1])

def mkdirs(*paths):
    for p in paths:
        Path(p).mkdir(parents=True, exist_ok=True)

def w(path, text):
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_text(text, encoding="utf-8")

# ---------- Chrome Default ----------
chrome = home / "Library/Application Support/Google/Chrome"
ch = chrome / "Default"
mkdirs(ch / "Network",
       ch / "IndexedDB/https_www.workbuddy.cn_0.indexeddb.leveldb",
       ch / "IndexedDB/https_example.org_0.indexeddb.leveldb",
       ch / "Service Worker/CacheStorage/https_www.workbuddy.cn_abc",
       ch / "Service Worker/CacheStorage/https_example.org_abc",
       ch / "Local Storage/leveldb", ch / "Session Storage",
       ch / "Cache/Cache_Data", ch / "Code Cache")
w(ch / "IndexedDB/https_www.workbuddy.cn_0.indexeddb.leveldb/CURRENT", "workbuddy idb\n")
w(ch / "IndexedDB/https_example.org_0.indexeddb.leveldb/CURRENT", "KEEP_IDB\n")
w(ch / "Service Worker/CacheStorage/https_www.workbuddy.cn_abc/index.txt", "https://www.workbuddy.cn/\n")
w(ch / "Service Worker/CacheStorage/https_example.org_abc/index.txt", "https://example.org/\n")
(ch / "Local Storage/leveldb/000003.log").write_bytes(b"\x00\x01_https://www.workbuddy.cn\x00wb-secret-localstorage\x00")
(ch / "Session Storage/000003.log").write_bytes(b"\x00_https://sso.codebuddy.cn\x00session-secret\x00")
w(ch / "Cache/Cache_Data/entry.bin", "cached workbuddy response\n")
w(ch / "Code Cache/code.bin", "cached workbuddy js\n")

c = sqlite3.connect(str(ch / "Network/Cookies"))
c.executescript("CREATE TABLE cookies(host_key TEXT, name TEXT, value TEXT);")
c.executemany("INSERT INTO cookies VALUES (?,?,?)", [
    (".workbuddy.cn", "wb_session", "COOKIE_SECRET_WB_SHOULD_GO"),
    ("www.workbuddy.cn", "wb_ui", "COOKIE_UI_SECRET_SHOULD_GO"),
    (".codebuddy.cn", "cb_session", "COOKIE_CB_SECRET_SHOULD_GO"),
    ("sso.copilot.tencent.com", "copilot_sess", "COOKIE_COPILOT_SECRET_SHOULD_GO"),
    ("sso.codebuddy.cn", "sso_sess", "COOKIE_SSO_SECRET_SHOULD_GO"),
    (".example.org", "keep_sess", "EXAMPLE_COOKIE_KEEP"),
])
c.commit(); c.close()
c = sqlite3.connect(str(ch / "Cookies"))
c.executescript("CREATE TABLE cookies(host_key TEXT, name TEXT, value TEXT);")
c.executemany("INSERT INTO cookies VALUES (?,?,?)", [
    ("api.workbuddy.cn", "wb_api", "COOKIE_LEGACY_SECRET_SHOULD_GO"),
    (".example.org", "legacy_keep", "EXAMPLE_LEGACY_COOKIE_KEEP"),
])
c.commit(); c.close()

c = sqlite3.connect(str(ch / "History"))
c.executescript("""
CREATE TABLE urls(id INTEGER PRIMARY KEY, url TEXT, title TEXT);
CREATE TABLE visits(id INTEGER PRIMARY KEY, url INTEGER, visit_time INTEGER);
CREATE TABLE downloads(id INTEGER PRIMARY KEY, tab_url TEXT, site_url TEXT, referrer TEXT);
CREATE TABLE downloads_url_chains(id INTEGER PRIMARY KEY, url TEXT);
CREATE TABLE keyword_search_terms(keyword_id INTEGER, term TEXT, normalized_term TEXT);
""")
c.executemany("INSERT INTO urls VALUES (?,?,?)", [
    (1, "https://www.workbuddy.cn/chat/HISTORY_SECRET_WB", "WorkBuddy secret chat"),
    (2, "https://www.codebuddy.cn/login/HISTORY_SECRET_CB", "CodeBuddy login"),
    (3, "https://sso.copilot.tencent.com/oauth", "Copilot SSO"),
    (4, "https://example.org/docs", "KEEP_HISTORY"),
])
c.executemany("INSERT INTO visits VALUES (?,?,?)", [(1,1,100),(2,2,200),(3,3,300),(4,4,400)])
c.executemany("INSERT INTO downloads VALUES (?,?,?,?)", [
    (1, "https://www.workbuddy.cn/download/secret-installer.dmg", "https://www.workbuddy.cn", "https://www.workbuddy.cn"),
    (2, "https://example.org/keep.zip", "https://example.org", "https://example.org"),
])
c.executemany("INSERT INTO downloads_url_chains VALUES (?,?)", [(1, "https://www.workbuddy.cn/download/secret-installer.dmg"), (2, "https://example.org/keep.zip")])
c.executemany("INSERT INTO keyword_search_terms VALUES (?,?,?)", [(1, "www.workbuddy.cn secret query", "www.workbuddy.cn secret query"), (2, "example.org keep query", "example.org keep query")])
c.commit(); c.close()

c = sqlite3.connect(str(ch / "Login Data"))
c.executescript("CREATE TABLE logins(origin_url TEXT, action_url TEXT, signon_realm TEXT, username_value TEXT, password_value BLOB);")
c.executemany("INSERT INTO logins VALUES (?,?,?,?,?)", [
    ("https://www.workbuddy.cn/login", "https://www.workbuddy.cn/login", "https://www.workbuddy.cn", "wb-user@example.org", b"SAVED_PASSWORD_SECRET_WB"),
    ("https://sso.copilot.tencent.com/login", "https://sso.copilot.tencent.com/login", "https://sso.copilot.tencent.com", "copilot-user", b"SAVED_PASSWORD_COPILOT"),
    ("https://example.org/login", "https://example.org/login", "https://example.org", "keep-user", b"KEEP_PASSWORD"),
])
c.commit(); c.close()

c = sqlite3.connect(str(ch / "QuotaManager"))
c.executescript("CREATE TABLE buckets(storage_key TEXT, host TEXT);")
c.executemany("INSERT INTO buckets VALUES (?,?)", [("https://www.workbuddy.cn", "www.workbuddy.cn"), ("https://example.org", "example.org")])
c.commit(); c.close()

w(ch / "Preferences", json.dumps({
    "profile": {"content_settings": {"exceptions": {"cookies": {
        "https://www.workbuddy.cn:443,*": {"setting": 1},
        "https://codebuddy.cn:443,*": {"setting": 1},
        "https://example.org:443,*": {"setting": 1},
    }}}},
    "keep_top_level": "KEEP_PREF",
}, ensure_ascii=False))
w(ch / "Network/Network Persistent State", json.dumps({
    "networks": {"network_list": [
        {"server": "https://www.workbuddy.cn:443", "secret": "NPS_SECRET_SHOULD_GO"},
        {"server": "https://example.org:443", "keep": "KEEP_NPS"},
    ]},
    "keep": "KEEP_NPS_TOP",
}))
w(ch / "Network/TransportSecurity", json.dumps({
    "sts": {"www.workbuddy.cn": {"expiry": 999999}, "codebuddy.cn": {"expiry": 888888}, "example.org": {"expiry": 777777}}
}))

# Chrome Profile 1：只含无关网站，必须保持原样
p1 = chrome / "Profile 1"
mkdirs(p1 / "Cache/Cache_Data")
w(p1 / "Preferences", json.dumps({"only": "example.org"}))
c = sqlite3.connect(str(p1 / "Cookies"))
c.executescript("CREATE TABLE cookies(host_key TEXT, name TEXT, value TEXT);")
c.execute("INSERT INTO cookies VALUES ('.example.org','p1_keep','P1_COOKIE_KEEP')")
c.commit(); c.close()
c = sqlite3.connect(str(p1 / "History"))
c.executescript("CREATE TABLE urls(id INTEGER PRIMARY KEY, url TEXT, title TEXT);")
c.execute("INSERT INTO urls VALUES (1, 'https://unrelated-site.test/page', 'UNRELATED_PROFILE_BYTES_KEEP')")
c.commit(); c.close()
w(p1 / "Cache/Cache_Data/cache.bin", "UNRELATED_PROFILE_CACHE_KEEP")

# ---------- Firefox ----------
ff = home / "Library/Application Support/Firefox/Profiles/test.default"
mkdirs(ff / "storage/default/https+++www.workbuddy.cn",
       ff / "storage/default/https+++sso.codebuddy.cn",
       ff / "storage/default/https+++example.org",
       ff / "cache2/entries")
w(ff / "storage/default/https+++www.workbuddy.cn/idb", "FF_WB_STORAGE_SHOULD_GO\n")
w(ff / "storage/default/https+++sso.codebuddy.cn/idb", "FF_SSO_STORAGE_SHOULD_GO\n")
w(ff / "storage/default/https+++example.org/idb", "FF_EXAMPLE_KEEP\n")
w(ff / "cache2/entries/ABC", "FF_CACHE_SECRET_SHOULD_GO\n")

c = sqlite3.connect(str(ff / "cookies.sqlite"))
c.executescript("CREATE TABLE moz_cookies(host TEXT, baseDomain TEXT, name TEXT, value TEXT);")
c.executemany("INSERT INTO moz_cookies VALUES (?,?,?,?)", [
    (".workbuddy.cn", "workbuddy.cn", "ff_wb", "FF_COOKIE_SECRET_WB"),
    ("www.codebuddy.cn", "codebuddy.cn", "ff_cb", "FF_COOKIE_SECRET_CB"),
    ("sso.copilot.tencent.com", "copilot.tencent.com", "ff_cp", "FF_COOKIE_SECRET_CP"),
    (".example.org", "example.org", "ff_keep", "FF_COOKIE_KEEP"),
])
c.commit(); c.close()

c = sqlite3.connect(str(ff / "places.sqlite"))
c.executescript("""
CREATE TABLE moz_places(id INTEGER PRIMARY KEY, url TEXT, rev_host TEXT, title TEXT);
CREATE TABLE moz_origins(id INTEGER PRIMARY KEY, host TEXT);
CREATE TABLE moz_historyvisits(id INTEGER PRIMARY KEY, place_id INTEGER);
""")
c.executemany("INSERT INTO moz_places VALUES (?,?,?,?)", [
    (1, "https://www.workbuddy.cn/ff-history", "cn.workbuddy.www.", "FF_WB_HISTORY_SECRET"),
    (2, "https://example.org/ff-keep", "gro.elpmaxe.", "FF_KEEP_HISTORY"),
])
c.executemany("INSERT INTO moz_origins VALUES (?,?)", [(1, "www.workbuddy.cn"), (2, "example.org")])
c.executemany("INSERT INTO moz_historyvisits VALUES (?,?)", [(1,1),(2,2)])
c.commit(); c.close()

c = sqlite3.connect(str(ff / "permissions.sqlite"))
c.executescript("CREATE TABLE moz_perms(origin TEXT, type TEXT);")
c.executemany("INSERT INTO moz_perms VALUES (?,?)", [("https://www.workbuddy.cn", "notifications"), ("https://example.org", "notifications")])
c.commit(); c.close()

c = sqlite3.connect(str(ff / "content-prefs.sqlite"))
c.executescript("CREATE TABLE groups(id INTEGER PRIMARY KEY, name TEXT);")
c.executemany("INSERT INTO groups VALUES (?,?)", [(1, "www.workbuddy.cn"), (2, "example.org")])
c.commit(); c.close()

c = sqlite3.connect(str(ff / "webappsstore.sqlite"))
c.executescript("CREATE TABLE webappsstore2(originKey TEXT, scope TEXT, key TEXT);")
c.executemany("INSERT INTO webappsstore2 VALUES (?,?,?)", [("www.workbuddy.cn:443", "https://www.workbuddy.cn", "wb_key"), ("example.org:443", "https://example.org", "keep_key")])
c.commit(); c.close()

w(ff / "logins.json", json.dumps({"logins": [
    {"host": "https://www.workbuddy.cn", "username": "ff-wb-user", "encrypted": "FF_LOGIN_SECRET_WB"},
    {"host": "https://sso.codebuddy.cn", "username": "ff-sso-user", "encrypted": "FF_LOGIN_SECRET_SSO"},
    {"host": "https://example.org", "username": "ff-keep-user", "encrypted": "FF_LOGIN_KEEP"},
], "version": 3}))
w(ff / "SiteSecurityServiceState.txt", "www.workbuddy.cn:443,0,0,0,999\n.example.org:443,0,0,0,999\n")

# ---------- Safari ----------
saf = home / "Library/Containers/com.apple.Safari/Data/Library"
mkdirs(saf / "Cookies", saf / "WebKit/WebsiteData/ResourceLoadStatistics/hash_wb",
       saf / "WebKit/WebsiteData/ResourceLoadStatistics/hash_sso",
       saf / "WebKit/WebsiteData/ResourceLoadStatistics/hash_example",
       saf / "Caches/com.apple.Safari/WebKitCache")
w(saf / "WebKit/WebsiteData/ResourceLoadStatistics/hash_wb/origin", "https://www.workbuddy.cn\n")
w(saf / "WebKit/WebsiteData/ResourceLoadStatistics/hash_sso/origin", "https://sso.codebuddy.cn\n")
w(saf / "WebKit/WebsiteData/ResourceLoadStatistics/hash_example/origin", "https://example.org\n")
w(saf / "Caches/com.apple.Safari/WebKitCache/wb.cache", "SAFARI_CACHE_SHOULD_GO\n")
mkdirs(home / "Library/Cookies")
(home / "Library/Cookies/HSTS.plist").write_bytes(plistlib.dumps({
    "sts": {"www.workbuddy.cn": {"expiry": 1}, "codebuddy.cn": {"expiry": 2}, "example.org": {"expiry": 3}}
}, fmt=plistlib.FMT_BINARY))
PYFIXBROWSER

echo "== 菜单16 彻底卸载：只读预演与拒绝非交互未确认 =="
# 历史已清空后再登记一次外部工作区，专门验证卸载阶段“解除登记但不误删外部代码目录”的提示。
python3 - "$W/workbuddy.db" "$ROOT/external-mycode" <<'PYFIXTURE'
import sqlite3, sys
conn = sqlite3.connect(sys.argv[1]); conn.execute('INSERT OR REPLACE INTO workspaces VALUES (?, ?)', (sys.argv[2], 300)); conn.commit(); conn.close()
PYFIXTURE
purge_workbuddy_all --dry-run > "$WORK/uninstall-dry.out" 2>&1
UD_RC=$?
check "彻底卸载 --dry-run 返回成功" "[ '$UD_RC' -eq 0 ]" "rc=$UD_RC"
check "预演列出临时目录里的 WebKit 沙箱目录" "grep -q 'com.apple.WebKit.WebContent+com.tencent.workbuddy.mac' '$WORK/uninstall-dry.out' && grep -q 'com.apple.WebKit.GPU+com.tencent.workbuddy.mac' '$WORK/uninstall-dry.out' && grep -q 'com.apple.WebKit.Networking+com.tencent.workbuddy.mac' '$WORK/uninstall-dry.out'"
check "卸载引擎按真实路径去重（修复 /var 与 /private/var 两种写法互相覆盖）" "grep -q 'kept_real' '$SOURCE_FILE' && grep -q 'real_pairs' '$SOURCE_FILE'"
check "预演列出应用本体/WorkBuddy数据/项目/Library缓存/LaunchAgent" "grep -q '应用程序包.*WorkBuddy.app' '$WORK/uninstall-dry.out' && grep -q '用户目录 (.workbuddy)' '$WORK/uninstall-dry.out' && grep -q 'Workbuddy开启无限N 后台自动更新 LaunchAgent' '$WORK/uninstall-dry.out' && grep -q 'WorkBuddyPatcher' '$WORK/uninstall-dry.out' && grep -q '应用缓存' '$WORK/uninstall-dry.out'"
check "预演列出真实登录态残留：CodeBuddyExtension / ~/.codebuddy / Logs/CodeBuddy / CrashReporter / /tmp 套接字" "grep -q '共享数据 (CodeBuddyExtension)' '$WORK/uninstall-dry.out' && grep -q '用户目录 (.codebuddy，WorkBuddy 内置 CodeBuddy CLI' '$WORK/uninstall-dry.out' && grep -q 'Logs/CodeBuddy' '$WORK/uninstall-dry.out' && grep -q 'WorkBuddy Computer Use_00000000' '$WORK/uninstall-dry.out' && grep -q '临时残留 (WorkBuddy.sock)' '$WORK/uninstall-dry.out'"
check "预演未改动 CodeBuddyExtension 凭证、~/.codebuddy 与套接字" "grep -q 'ACCOUNT_CREDENTIAL_SHOULD_GO' '$HOME/Library/Application Support/CodeBuddyExtension/Data/Public/auth/workbuddy-desktop-ai.info' && [ -s '$HOME/.codebuddy/local_storage/entry_abc.info' ] && [ -S '$ROOT/tmp/WorkBuddy.sock' ]"
check "预演列出外部目录但声明不删" "grep -q '安全提示' '$WORK/uninstall-dry.out' && grep -q '$ROOT/external-mycode' '$WORK/uninstall-dry.out'"
check "预演不关闭客户端、不删任何内容" "[ '$CLOSE_CALLS' -eq '$CLOSE_BEFORE' ] && [ -s '$ROOT/Applications/WorkBuddy.app/Contents/Info.plist' ] && [ -s '$W/settings.json' ] && [ -s '$HOME/.local/share/fuwuqi/ddy-infinite-n/cache.bin' ]"
check "预演列出已安装 CLI 全局包/命令入口/Tencent SDK/Homebrew Cask/系统目录/编辑器扩展" "grep -q '全局 Node 包 (workbuddy-cli)' '$WORK/uninstall-dry.out' && grep -q '全局 Node 包 (@workbuddy/cli)' '$WORK/uninstall-dry.out' && grep -q '命令行入口 (workbuddy)' '$WORK/uninstall-dry.out' && grep -q 'workbuddy-cloud-sdk' '$WORK/uninstall-dry.out' && grep -q 'Caskroom/workbuddy' '$WORK/uninstall-dry.out' && grep -q 'opt/WorkBuddy' '$WORK/uninstall-dry.out' && grep -q '已安装扩展 (tencent.workbuddy-ai-1.2.3)' '$WORK/uninstall-dry.out'"
check "预演列出浏览器 Chrome/Firefox/Safari 网页登录账号痕迹" "grep -q 'Google Chrome \[Default\]：Cookies/历史/保存的密码等 15 条' '$WORK/uninstall-dry.out' && grep -q '含 LocalStorage/SessionStorage' '$WORK/uninstall-dry.out' && grep -q 'Firefox \[test.default\]：Cookies/历史/登录记录等 11 条' '$WORK/uninstall-dry.out' && grep -q 'Safari：登录 Cookies 0 条，历史/缓存/HSTS 记录 2 条，站点存储目录 2 个' '$WORK/uninstall-dry.out'"
check "预演列出 Shell 配置里的 WORKBUDDY_* 与 WBX_* 行" "grep -q '\[Shell 环境变量\] 2 个配置文件' '$WORK/uninstall-dry.out' && grep -q '.zshrc（第 2, 3 行）' '$WORK/uninstall-dry.out' && grep -q '.bashrc（第 1 行）' '$WORK/uninstall-dry.out'"
check "机器可读行不出现在用户可见输出中" "! grep -q '__WBX_LS_COUNT__' '$WORK/uninstall-dry.out'"
check "预演不删 CLI/扩展/浏览器数据/Shell 密钥" "grep -q 'WB_CLI_SOURCE_SHOULD_GO' '$HOME/.npm-global/lib/node_modules/workbuddy-cli/bin/workbuddy.mjs' && [ -x '$HOME/.local/bin/workbuddy' ] && [ -s '$HOME/.vscode/extensions/tencent.workbuddy-ai-1.2.3/extension.js' ] && grep -q 'COOKIE_SECRET_WB_SHOULD_GO' '$HOME/Library/Application Support/Google/Chrome/Default/Network/Cookies' && grep -q 'WORKBUDDY_API_KEY=\"wb-secret-key-should-go\"' '$HOME/.zshrc'"
purge_workbuddy_all </dev/null > "$WORK/uninstall-notty.out" 2>&1
check "非交互未 --yes 时拒绝卸载，应用与密钥仍在" "[ $? -ne 0 ] && grep -q '需要交互确认' '$WORK/uninstall-notty.out' && [ -s '$ROOT/Applications/WorkBuddy.app/Contents/Info.plist' ] && [ -s '$W/auth/workbuddy-desktop.info' ]"

echo "== 菜单16 彻底卸载：正式执行与复检 =="
CLOSE_BROWSER_BEFORE=$CLOSE_BROWSER_CALLS
purge_workbuddy_all --yes > "$WORK/uninstall.out" 2>&1
UN_RC=$?
check "彻底卸载执行返回成功" "[ '$UN_RC' -eq 0 ]" "rc=$UN_RC"
check "卸载前停止 WorkBuddy 并移除 Workbuddy开启无限N 后台守护" "[ '$CLOSE_CALLS' -eq $((CLOSE_BEFORE + 1)) ] && [ '$WATCH_REMOVE_CALLS' -eq 1 ]"
check "输出删除统计与复检通过" "grep -q '已删除 .*WorkBuddy' '$WORK/uninstall.out' && grep -q '复检通过：未发现 WorkBuddy' '$WORK/uninstall.out'"
check "彻底卸载 --yes 默认退出浏览器并清除相关 LocalStorage" "[ '$CLOSE_BROWSER_CALLS' -eq $((CLOSE_BROWSER_BEFORE + 1)) ] && grep -q '已清理浏览器网页登录数据' '$WORK/uninstall.out' && grep -q '已彻底清空 1 个 Chromium 配置档中含 WorkBuddy / CodeBuddy 痕迹的 LocalStorage 与 SessionStorage' '$WORK/uninstall.out' && grep -q '已清理 2 个 Shell 配置文件中的 WORKBUDDY_\* 环境变量/API 密钥行' '$WORK/uninstall.out'"
check "复检输出明确包含 已安装 CLI、Shell 与浏览器登录账号" "grep -q '复检通过：未发现 WorkBuddy 应用、已安装 CLI' '$WORK/uninstall.out' && grep -q 'Shell 环境变量或浏览器网页登录账号残留' '$WORK/uninstall.out'"
check "应用本体、~/Applications 副本、废纸篓副本全部删除" "[ ! -e '$ROOT/Applications/WorkBuddy.app' ] && [ ! -e '$HOME/Applications/WorkBuddy AI.app' ] && [ ! -e '$HOME/.Trash/WorkBuddy.app' ]"
check "家目录下的 .workbuddy*（含 API/auth/项目/设置）全部删除" "[ ! -e '$W' ] && [ ! -e '$HOME/.workbuddy-key-fallback' ] && [ ! -e '$HOME/.workbuddy-key-fallback-dir' ]"
check "重装自动登录的根因已清除：CodeBuddyExtension 账号/令牌、~/.codebuddy 内置 CLI 数据、Logs/CodeBuddy 全部删除" "[ ! -e '$HOME/Library/Application Support/CodeBuddyExtension' ] && [ ! -e '$HOME/.codebuddy' ] && [ ! -e '$HOME/Library/Logs/CodeBuddy' ]"
check "CrashReporter 中 WorkBuddy 崩溃报告删除，其它应用崩溃报告保留" "[ ! -e '$HOME/Library/Application Support/CrashReporter/WorkBuddy Computer Use_00000000-0000-0000-0000-000000000000.plist' ] && grep -q 'OTHER_CRASH_PLIST_KEEP' '$HOME/Library/Application Support/CrashReporter/UnrelatedApp_00000000.plist'"
check "退出残留的 /tmp Unix 套接字被 unlink 删除" "[ ! -e '$ROOT/tmp/WorkBuddy.sock' ] && [ ! -S '$ROOT/tmp/WorkBuddy.sock' ]"
check "家目录下的 WorkBuddy 项目目录全部删除" "[ ! -e '$HOME/WorkBuddy' ]"
for rel in "Application Support/com.tencent.workbuddy.mac" "Application Support/WorkBuddyPatcher" "Application Support/WorkBuddy" "Caches/com.tencent.workbuddy.mac" "HTTPStorages/com.tencent.workbuddy.mac" "WebKit/com.tencent.workbuddy.mac" "Containers/com.tencent.workbuddy.mac.WechatShare" "Application Scripts/com.tencent.workbuddy.mac.WechatShare" "Preferences/com.tencent.workbuddy.mac.plist" "Logs/WorkBuddy" "Saved Application State/com.tencent.workbuddy.mac.savedState" "LaunchAgents/com.fuwuqi.ddy-infinite-n.plist" "Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments/com.tencent.workbuddy.mac.sfl4"; do
    if [ ! -e "$HOME/Library/$rel" ]; then PASS=$((PASS + 1)); else bad "Library 残留: $rel"; fi
done
ok "家目录下的 Library 下 WorkBuddy/com.tencent.workbuddy*/WorkBuddyPatcher/最近文稿/LaunchAgent 全部删除"
check "Workbuddy开启无限N 工具缓存与状态在彻底卸载时删除" "[ ! -e '$HOME/.local/share/fuwuqi/ddy-infinite-n' ] && [ ! -e '$HOME/.local/state/fuwuqi/ddy-infinite-n' ]"
check "临时套接字与 /Users/Shared 的 WorkBuddy 日志删除" "[ ! -e '$ROOT/tmp/workbuddy-sandbox-center-123' ] && [ ! -e '$ROOT/Users/Shared/WorkBuddyCrash.log' ]"
check "macOS WebKit 沙箱临时目录（com.apple.WebKit.*+com.tencent.workbuddy.mac）全部删除" "[ ! -e '$ROOT/tmp/com.apple.WebKit.WebContent+com.tencent.workbuddy.mac' ] && [ ! -e '$ROOT/tmp/com.apple.WebKit.GPU+com.tencent.workbuddy.mac' ] && [ ! -e '$ROOT/tmp/com.apple.WebKit.Networking+com.tencent.workbuddy.mac' ] && [ ! -e '$ROOT/tmp/com.tencent.workbuddy.mac' ]"
check "无关应用/用户文件/外部原始代码/系统共享文件/临时文件完整保留" "grep -q 'OTHER_APP_KEEP' '$ROOT/Applications/Other.app/Contents/keep.txt' && grep -q 'UNRELATED_HOME_FILE_KEEP' '$HOME/notes.txt' && grep -q 'EXTERNAL_USER_CODE_KEEP' '$ROOT/external-mycode/keep.txt' && grep -q 'UNRELATED_PREFS_KEEP' '$HOME/Library/Preferences/com.apple.unrelated.plist' && grep -q 'SYSTEM_SHARED_UNRELATED_KEEP' '$ROOT/Users/Shared/unrelated.log' && grep -q 'UNRELATED_TEMP_KEEP' '$ROOT/tmp/keep.tmp'"
check "外部目录保留在输出提示中" "grep -q '不属于 WorkBuddy 数据，按安全策略未删除' '$WORK/uninstall.out' && grep -q '$ROOT/external-mycode' '$WORK/uninstall.out'"
check "WorkBuddy CLI 全局包、命令行入口、Tencent SDK、Cask、系统安装目录与编辑器扩展全部删除" "[ ! -e '$HOME/.npm-global/lib/node_modules/workbuddy-cli' ] && [ ! -e '$HOME/.npm-global/lib/node_modules/@workbuddy/cli' ] && [ ! -e '$HOME/.local/bin/workbuddy' ] && [ ! -e '$HOME/.local/bin/wb' ] && [ ! -e '$HOME/.bun/bin/workbuddy' ] && [ ! -e '$ROOT/usr/local/bin/workbuddy' ] && [ ! -e '$ROOT/usr/local/lib/node_modules/@tencent-ai/workbuddy-cloud-sdk' ] && [ ! -e '$ROOT/opt/homebrew/Caskroom/workbuddy' ] && [ ! -e '$ROOT/opt/WorkBuddy' ] && [ ! -e '$HOME/.vscode/extensions/tencent.workbuddy-ai-1.2.3' ]"
check "无关 CLI/npm 包/编辑器扩展/其他 Cask 保留" "grep -q UNRELATED_WB_KEEP '$HOME/.local/bin/wb-unrelated' && grep -q UNRELATED_NPM_KEEP '$HOME/.npm-global/lib/node_modules/unrelated-tool/index.js' && grep -q EXT_OTHER_KEEP '$HOME/.vscode/extensions/other.ext-9.9.9/extension.js' && grep -q BREW_OTHER_KEEP '$ROOT/opt/homebrew/Caskroom/other-cask/1.0/app'"
check "Shell 配置命中行已删除、其他行与权限保留、无含密钥备份" "! grep -q 'WORKBUDDY_\|WBX_' '$HOME/.zshrc' '$HOME/.bashrc' && grep -q 'export EDITOR=vim' '$HOME/.bashrc' && grep -q 'export PATH=' '$HOME/.zshrc' && grep -q 'UNRELATED_API_KEY' '$HOME/.zshrc' && grep -q \"alias ll='ls -la'\" '$HOME/.zshrc' && ! grep -rIl 'wb-secret-key-should-go\|wbx-secret-should-go' '$HOME' >/dev/null 2>&1"
python3 - "$HOME" <<'PYVERIFYBROWSER' > "$WORK/browser-verify.out" 2>&1
import json, plistlib, sqlite3, sys
from pathlib import Path

home = Path(sys.argv[1])
res = {}

def q(db, sql):
    c = sqlite3.connect(str(db))
    try:
        return c.execute(sql).fetchall()
    finally:
        c.close()

def has_target(text):
    low = str(text).lower()
    return any(d in low for d in ("workbuddy.cn", "workbuddy.ai", "workbuddy.link", "codebuddy.cn", "codebuddy.ai", "copilot.tencent.com", "copilot-staging", "staging-copilot", "staging-codebuddy"))

# ---------------- Chrome ----------------
ch = home / "Library/Application Support/Google/Chrome/Default"
errs = []
hosts = [r[0] for r in q(ch / "Network/Cookies", "SELECT host_key FROM cookies")]
if hosts != [".example.org"]:
    errs.append(f"Network/Cookies hosts={hosts}")
hosts2 = [r[0] for r in q(ch / "Cookies", "SELECT host_key FROM cookies")]
if hosts2 != [".example.org"]:
    errs.append(f"Cookies hosts={hosts2}")
urls = [r[0] for r in q(ch / "History", "SELECT url FROM urls")]
if urls != ["https://example.org/docs"]:
    errs.append(f"History urls={urls}")
if q(ch / "History", "SELECT count(*) FROM visits")[0][0] != 1:
    errs.append("History visits not cleaned")
if q(ch / "History", "SELECT count(*) FROM downloads")[0][0] != 1:
    errs.append("History downloads not cleaned")
if [r[0] for r in q(ch / "History", "SELECT url FROM downloads_url_chains")] != ["https://example.org/keep.zip"]:
    errs.append("downloads_url_chains wrong")
if [r[0] for r in q(ch / "History", "SELECT term FROM keyword_search_terms")] != ["example.org keep query"]:
    errs.append("keyword_search_terms wrong")
logins = [r[0] for r in q(ch / "Login Data", "SELECT origin_url FROM logins")]
if logins != ["https://example.org/login"]:
    errs.append(f"Login Data origins={logins}")
buckets = [r[0] for r in q(ch / "QuotaManager", "SELECT host FROM buckets")]
if buckets != ["example.org"]:
    errs.append(f"QuotaManager buckets={buckets}")
pref = (ch / "Preferences").read_text(encoding="utf-8")
if "workbuddy" in pref.lower() or "codebuddy" in pref.lower() or "KEEP_PREF" not in pref or "example.org" not in pref:
    errs.append(f"Preferences wrong: {pref[:200]}")
nps = (ch / "Network/Network Persistent State").read_text(encoding="utf-8")
if "workbuddy" in nps.lower() or "KEEP_NPS" not in nps or "example.org" not in nps:
    errs.append(f"NPS wrong: {nps[:200]}")
ts = (ch / "Network/TransportSecurity").read_text(encoding="utf-8")
if "workbuddy" in ts.lower() or "codebuddy" in ts.lower() or "example.org" not in ts:
    errs.append(f"TransportSecurity wrong: {ts[:200]}")
if (ch / "IndexedDB/https_www.workbuddy.cn_0.indexeddb.leveldb").exists():
    errs.append("IndexedDB workbuddy dir remains")
if not (ch / "IndexedDB/https_example.org_0.indexeddb.leveldb/CURRENT").is_file():
    errs.append("IndexedDB example dir lost")
if (ch / "Service Worker/CacheStorage/https_www.workbuddy.cn_abc").exists():
    errs.append("ServiceWorker workbuddy storage remains")
if not (ch / "Service Worker/CacheStorage/https_example.org_abc/index.txt").is_file():
    errs.append("ServiceWorker example storage lost")
if (ch / "Local Storage/leveldb").exists() or (ch / "Session Storage").exists():
    errs.append("LocalStorage/SessionStorage not wiped")
if (ch / "Cache/Cache_Data").exists() and any((ch / "Cache/Cache_Data").iterdir()):
    errs.append("Cache_Data not cleared")
if (ch / "Cache").exists() and any((ch / "Cache").iterdir()):
    errs.append("Cache not cleared")
if any((ch / "Code Cache").iterdir()):
    errs.append("Code Cache not cleared")
raw_cookie = (ch / "Network/Cookies").read_bytes()
raw_login = (ch / "Login Data").read_bytes()
for secret in (b"COOKIE_SECRET_WB_SHOULD_GO", b"COOKIE_CB_SECRET_SHOULD_GO", b"COOKIE_COPILOT_SECRET_SHOULD_GO"):
    if secret in raw_cookie:
        errs.append(f"cookie secret remains in raw DB: {secret!r}")
if b"SAVED_PASSWORD_SECRET_WB" in raw_login or b"SAVED_PASSWORD_COPILOT" in raw_login:
    errs.append("saved password secret remains in raw DB")
res["OK_CHROME"] = not errs
if errs:
    print("FAIL_CHROME " + "; ".join(errs))

# ---------------- Chrome unrelated profile ----------------
errs2 = []
p1 = home / "Library/Application Support/Google/Chrome/Profile 1"
if [r[0] for r in q(p1 / "Cookies", "SELECT value FROM cookies")] != ["P1_COOKIE_KEEP"]:
    errs2.append("Profile1 cookie lost")
if q(p1 / "History", "SELECT url, title FROM urls") != [("https://unrelated-site.test/page", "UNRELATED_PROFILE_BYTES_KEEP")]:
    errs2.append("Profile1 History modified")
if (p1 / "Cache/Cache_Data/cache.bin").read_text(encoding="utf-8") != "UNRELATED_PROFILE_CACHE_KEEP":
    errs2.append("Profile1 cache modified")
if json.loads((p1 / "Preferences").read_text(encoding="utf-8")) != {"only": "example.org"}:
    errs2.append("Profile1 Preferences modified")
res["OK_OTHER_SITES"] = not errs2
if errs2:
    print("FAIL_OTHER_SITES " + "; ".join(errs2))
else:
    # 其它网站保留：Firefox / Safari
    ff0 = home / "Library/Application Support/Firefox/Profiles/test.default"
    checks = [
        ([r[0] for r in q(ff0 / "cookies.sqlite", "SELECT host FROM moz_cookies")] == [".example.org"], "FF keep cookie lost"),
        ([r[0] for r in q(ff0 / "places.sqlite", "SELECT url FROM moz_places")] == ["https://example.org/ff-keep"], "FF keep history lost"),
        ([r[0] for r in q(ff0 / "places.sqlite", "SELECT host FROM moz_origins")] == ["example.org"], "FF moz_origins wrong"),
        (q(ff0 / "places.sqlite", "SELECT count(*) FROM moz_historyvisits")[0][0] == 1, "FF visits wrong"),
        ([r[0] for r in q(ff0 / "permissions.sqlite", "SELECT origin FROM moz_perms")] == ["https://example.org"], "FF permissions wrong"),
        ([r[0] for r in q(ff0 / "content-prefs.sqlite", "SELECT name FROM groups")] == ["example.org"], "FF content-prefs wrong"),
        ([r[0] for r in q(ff0 / "webappsstore.sqlite", "SELECT scope FROM webappsstore2")] == ["https://example.org"], "FF webappsstore wrong"),
    ]
    for ok, msg in checks:
        if not ok:
            errs2.append(msg)
    logins_ff = json.loads((ff0 / "logins.json").read_text(encoding="utf-8"))["logins"]
    if len(logins_ff) != 1 or logins_ff[0].get("host") != "https://example.org":
        errs2.append(f"FF logins wrong: {logins_ff}")
    if not (ff0 / "storage/default/https+++example.org/idb").is_file():
        errs2.append("FF example storage lost")
    if not (home / "Library/Containers/com.apple.Safari/Data/Library/WebKit/WebsiteData/ResourceLoadStatistics/hash_example/origin").is_file():
        errs2.append("Safari example origin lost")
    res["OK_OTHER_SITES"] = not errs2
    if errs2:
        print("FAIL_OTHER_SITES " + "; ".join(errs2))

# ---------------- Firefox ----------------
ferrs = []
c_hosts = [r[0] for r in q(ff0 / "cookies.sqlite", "SELECT host FROM moz_cookies")]
if c_hosts != [".example.org"]:
    ferrs.append(f"moz_cookies hosts={c_hosts}")
if [r[0] for r in q(ff0 / "places.sqlite", "SELECT host FROM moz_origins")] != ["example.org"]:
    ferrs.append("moz_origins not cleaned")
if q(ff0 / "places.sqlite", "SELECT count(*) FROM moz_historyvisits")[0][0] != 1:
    ferrs.append("moz_historyvisits not cleaned")
if len(json.loads((ff0 / "logins.json").read_text(encoding="utf-8"))["logins"]) != 1:
    ferrs.append("logins.json not cleaned")
if (ff0 / "storage/default/https+++www.workbuddy.cn").exists() or (ff0 / "storage/default/https+++sso.codebuddy.cn").exists():
    ferrs.append("FF target storage remains")
if (ff0 / "cache2/entries").exists():
    ferrs.append("FF cache2 entries remain")
s3 = (ff0 / "SiteSecurityServiceState.txt").read_text(encoding="utf-8")
if "workbuddy" in s3.lower() or "example.org" not in s3:
    ferrs.append(f"FF HSTS wrong: {s3!r}")
raw_ff_cookie = (ff0 / "cookies.sqlite").read_bytes()
for secret in (b"FF_COOKIE_SECRET_WB", b"FF_COOKIE_SECRET_CB", b"FF_COOKIE_SECRET_CP"):
    if secret in raw_ff_cookie:
        ferrs.append(f"FF cookie secret remains in raw DB: {secret!r}")
if b"FF_LOGIN_SECRET_WB" in (ff0 / "logins.json").read_bytes():
    ferrs.append("FF login secret remains")
res["OK_FIREFOX"] = not ferrs
if ferrs:
    print("FAIL_FIREFOX " + "; ".join(ferrs))

# ---------------- Safari ----------------
serrs = []
hsts = plistlib.loads((home / "Library/Cookies/HSTS.plist").read_bytes())
if set(hsts.get("sts", {}).keys()) != {"example.org"}:
    serrs.append(f"HSTS keys={list(hsts.get('sts', {}).keys())}")
wd = home / "Library/Containers/com.apple.Safari/Data/Library/WebKit/WebsiteData/ResourceLoadStatistics"
if (wd / "hash_wb").exists() or (wd / "hash_sso").exists():
    serrs.append("Safari target origin dirs remain")
if not (wd / "hash_example/origin").is_file():
    serrs.append("Safari example origin lost")
if (home / "Library/Containers/com.apple.Safari/Data/Library/Caches/com.apple.Safari/WebKitCache/wb.cache").exists():
    serrs.append("Safari cache remains")
res["OK_SAFARI"] = not serrs
if serrs:
    print("FAIL_SAFARI " + "; ".join(serrs))

# ---------------- 全局秘密与备份残留 ----------------
gerrs = []
for p in home.rglob("*"):
    try:
        if p.is_file() and p.stat().st_size < 3_000_000:
            data = p.read_bytes()
            for secret in (b"wb-secret-key-should-go", b"wbx-secret-should-go"):
                if secret in data:
                    gerrs.append(f"secret remains in {p}")
    except OSError:
        pass
if list(home.rglob("*.wbx-bak*")) or list(home.rglob("*.wbx.bak*")):
    gerrs.append("shell backup remains")
res["OK_NO_SECRET"] = not gerrs
if gerrs:
    print("FAIL_NO_SECRET " + "; ".join(gerrs[:5]))

for k in ("OK_CHROME", "OK_FIREFOX", "OK_SAFARI", "OK_OTHER_SITES", "OK_NO_SECRET"):
    if res.get(k):
        print(k)
PYVERIFYBROWSER
check "Chrome 登录 Cookie（含 SSO/Copilot/CodeBuddy）、保存的密码、历史、下载、站点配置、IndexedDB、SW、缓存全部精准清除" "grep -q '^OK_CHROME$' '$WORK/browser-verify.out'"
check "Chrome LocalStorage/SessionStorage 中 WorkBuddy 痕迹已清空，无关 Profile 1 原样保留" "grep -q '^OK_OTHER_SITES$' '$WORK/browser-verify.out' && [ ! -e '$HOME/Library/Application Support/Google/Chrome/Default/Local Storage/leveldb' ] && [ -s '$HOME/Library/Application Support/Google/Chrome/Profile 1/History' ]"
check "Firefox Cookies/历史/权限/站点存储/saved logins/logins.json/HSTS/cache2 全部精准清除" "grep -q '^OK_FIREFOX$' '$WORK/browser-verify.out'"
check "Safari HSTS 与 WebsiteData 站点目录精准清除，其它网站 origin 保留" "grep -q '^OK_SAFARI$' '$WORK/browser-verify.out' && grep -q '^OK_OTHER_SITES$' '$WORK/browser-verify.out'"
check "沙箱用户目录中不再残留任何 Shell API 密钥或含密钥备份" "grep -q '^OK_NO_SECRET$' '$WORK/browser-verify.out'"
purge_workbuddy_all --dry-run > "$WORK/uninstall-clean-again.out" 2>&1
check "卸载后复扫：已是未安装状态" "[ $? -eq 0 ] && grep -q '已是未安装状态' '$WORK/uninstall-clean-again.out'"

echo "== 菜单16 卸载收尾：系统临时目录被 WebKit XPC 重建后的重试与复检 =="
# 回归：macOS 上 WorkBuddy 退出后 WebKit XPC 会在 /private/var/folders/.../T 重建
# com.apple.WebKit.*+com.tencent.workbuddy.mac 容器。引擎会重试删除并 time.sleep(0.5)，
# 早期版本漏了 import time，只在这条分支抛 NameError，导致复检没跑、界面报“卸载未完全成功”。
wbx_make_engine > "$WORK/engine_retry.py" || bad "导出卸载引擎失败"
RETRY_HOME="$WORK/retryhome"
RETRY_TMP="$ROOT/tmp/com.apple.WebKit.WebContent+com.tencent.workbuddy.mac"
mkdir -p "$RETRY_HOME" "$RETRY_TMP"
printf 'rebuilt-by-webkit\n' > "$RETRY_TMP/container.plist"
python3 - "$WORK/engine_retry.py" "$RETRY_HOME" "$ROOT" "$(id -un)" > "$WORK/uninstall-rebuild.out" 2>&1 <<'PYRETRY'
import importlib.util
import os
import sys
from pathlib import Path

engine, home, root, user = sys.argv[1:5]
os.environ["BOX_WORKBUDDY_TEST_ROOT"] = root
spec = importlib.util.spec_from_file_location("wbx_retry_engine", engine)
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)

target = Path(root) / "tmp" / "com.apple.WebKit.WebContent+com.tencent.workbuddy.mac"
orig_remove = m.remove_target
state = {"removals": 0, "recreated": False}

def flaky_remove(path):
    ok, err = orig_remove(path)
    if ok and Path(path) == target:
        state["removals"] += 1
        if not state["recreated"]:
            # 模拟 WebKit XPC 服务在清理后立刻重建同名临时容器。
            target.mkdir(parents=True, exist_ok=True)
            (target / "rebuilt.plist").write_text("rebuilt once\n", encoding="utf-8")
            state["recreated"] = True
            print("__RETRY_SIM__ recreated once", flush=True)
    return ok, err

m.remove_target = flaky_remove
sys.argv = [engine, "uninstall-clean", user, home, "Darwin", "ls=1,env=1"]
rc = m.main()
print(f"__RETRY_SIM__ removed={state['removals']} recreated={state['recreated']}")
sys.exit(rc)
PYRETRY
RETRY_RC=$?
check "临时容器被重建后走重试分支不抛 NameError 并完成复检" "[ '$RETRY_RC' -eq 0 ] && grep -q '__RETRY_SIM__ removed=2 recreated=True' '$WORK/uninstall-rebuild.out' && grep -q '复检通过：未发现 WorkBuddy' '$WORK/uninstall-rebuild.out'" "rc=$RETRY_RC"
check "重试后重建的临时容器确实被删干净" "[ ! -e '$RETRY_TMP' ]"
python3 - "$WORK/engine_retry.py" "$WORK/rm-fail-case" > "$WORK/remove-target-check.out" 2>&1 <<'PYRMTARGET'
import importlib.util
import sys
from pathlib import Path

engine, case = sys.argv[1:3]
spec = importlib.util.spec_from_file_location("wbx_rm_engine", engine)
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)

d = Path(case)
d.mkdir(parents=True, exist_ok=True)
(d / "still-here").write_text("x", encoding="utf-8")
orig_rmtree = m.shutil.rmtree
# 模拟旧版 onerror 吞掉 rmdir 的 Operation not permitted：rmtree 没报错，但目录原封不动。
m.shutil.rmtree = lambda *a, **k: None
ok, err = m.remove_target(d)
print("STILL_THERE", ok, bool(err), d.exists())
m.shutil.rmtree = orig_rmtree
ok2, err2 = m.remove_target(d)
print("REAL_REMOVE", ok2, err2 == "", not d.exists())
PYRMTARGET
check "受保护目录删不掉时 remove_target 返回失败并带原因，不再谎报已删除；可删目录仍正常删除" "grep -q '^STILL_THERE False True True$' '$WORK/remove-target-check.out' && grep -q '^REAL_REMOVE True True True$' '$WORK/remove-target-check.out'"

echo "== 菜单16：macOS 托管 WebKit 空沙箱容器不阻塞卸载成功 =="
# 真实环境：WorkBuddy 退出后 /private/var/folders/.../T 留下
# com.apple.WebKit.{GPU,Networking,WebContent}+com.workbuddy.workbuddy-ai，空目录带 sunlnk(0x100000)
# 与 com.apple.rootless。普通用户 rmdir 返回 EPERM，属于系统托管空壳，不该让整个卸载返回 1。
mkdir -p "$WORK/managed-unit/com.apple.WebKit.GPU+com.workbuddy.workbuddy-ai"
python3 - "$WORK/engine_retry.py" "$WORK/managed-unit/com.apple.WebKit.GPU+com.workbuddy.workbuddy-ai" > "$WORK/managed-classify.out" 2>&1 <<'PYCLASSIFY'
import importlib.util
import stat
import sys
import types
from pathlib import Path

engine, d = sys.argv[1:3]
d = Path(d)
spec = importlib.util.spec_from_file_location("wbx_managed_unit", engine)
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)

orig_lstat, orig_which, orig_run, orig_rebuild = m.os.lstat, m.shutil.which, m.subprocess.run, m.is_mac_rebuildable_temp
try:
    m.is_mac_rebuildable_temp = lambda p: True
    m.shutil.which = lambda name: "/usr/bin/xattr" if name == "xattr" else orig_which(name)
    m.subprocess.run = lambda *a, **k: types.SimpleNamespace(returncode=0)
    m.os.lstat = lambda path: types.SimpleNamespace(st_mode=stat.S_IFDIR | 0o700, st_flags=0x100000)
    print("EMPTY_SUNLNK_ROOTLESS", m.is_macos_managed_webkit_temp(d))
    (d / "chat.db").write_text("payload", encoding="utf-8")
    print("NONEMPTY_NOT_MANAGED", m.is_macos_managed_webkit_temp(d))
    (d / "chat.db").unlink()
    m.os.lstat = lambda path: types.SimpleNamespace(st_mode=stat.S_IFDIR | 0o700, st_flags=0)
    print("NO_SUNLNK_NOT_MANAGED", m.is_macos_managed_webkit_temp(d))
    m.os.lstat = orig_lstat
    print("REAL_UNPROTECTED_NOT_MANAGED", m.is_macos_managed_webkit_temp(d))
finally:
    m.os.lstat, m.shutil.which, m.subprocess.run, m.is_mac_rebuildable_temp = orig_lstat, orig_which, orig_run, orig_rebuild
PYCLASSIFY
check "托管容器判定：仅空目录 + sunlnk + com.apple.rootless + WorkBuddy WebKit 名称才算，非空/无标志/普通目录都不算" "grep -q '^EMPTY_SUNLNK_ROOTLESS True$' '$WORK/managed-classify.out' && grep -q '^NONEMPTY_NOT_MANAGED False$' '$WORK/managed-classify.out' && grep -q '^NO_SUNLNK_NOT_MANAGED False$' '$WORK/managed-classify.out' && grep -q '^REAL_UNPROTECTED_NOT_MANAGED False$' '$WORK/managed-classify.out'"

MANAGED_HOME="$WORK/managedhome"
MANAGED_TMP="$ROOT/tmp/com.apple.WebKit.WebContent+com.workbuddy.workbuddy-ai"
mkdir -p "$MANAGED_HOME" "$MANAGED_TMP"
python3 - "$WORK/engine_retry.py" "$MANAGED_HOME" "$ROOT" "$(id -un)" > "$WORK/uninstall-managed.out" 2>&1 <<'PYMANAGED'
import importlib.util
import os
import sys
from pathlib import Path

engine, home, root, user = sys.argv[1:5]
os.environ["BOX_WORKBUDDY_TEST_ROOT"] = root
spec = importlib.util.spec_from_file_location("wbx_managed_e2e", engine)
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)

target = Path(root) / "tmp" / "com.apple.WebKit.WebContent+com.workbuddy.workbuddy-ai"
orig_helper, orig_remove = m.is_macos_managed_webkit_temp, m.remove_target
m.is_macos_managed_webkit_temp = lambda p: Path(p) == target

def deny(path):
    if Path(path) == target:
        return False, "[Errno 1] Operation not permitted: '" + str(path) + "'"
    return orig_remove(path)

m.remove_target = deny
sys.argv = [engine, "uninstall-scan", user, home, "Darwin", ""]
scan_rc = m.main()
print(f"__SCAN_RC__={scan_rc}")
sys.argv = [engine, "uninstall-clean", user, home, "Darwin", "ls=1,env=1"]
clean_rc = m.main()
print(f"__CLEAN_RC__={clean_rc} target_still_there={target.exists()}")
sys.exit(clean_rc)
PYMANAGED
MANAGED_RC=$?
check "只剩系统托管空容器时卸载返回成功，不再报 EPERM / 复检仍有残留" "[ '$MANAGED_RC' -eq 0 ] && grep -q '^__SCAN_RC__=0$' '$WORK/uninstall-managed.out' && grep -q '^__CLEAN_RC__=0 target_still_there=True$' '$WORK/uninstall-managed.out' && ! grep -q '复检仍有残留' '$WORK/uninstall-managed.out' && ! grep -q 'Operation not permitted' '$WORK/uninstall-managed.out'"
check "预演把系统托管空容器单独说明，不谎称会全部永久删除" "grep -q '只有 macOS 系统托管的空沙箱容器' '$WORK/uninstall-managed.out' && grep -q '不计为卸载残留' '$WORK/uninstall-managed.out'"
check "正式卸载明确说明系统托管空容器不含数据、不计残留，并输出复检通过" "grep -q '不计为卸载残留' '$WORK/uninstall-managed.out' && grep -q '复检通过：未发现 WorkBuddy' '$WORK/uninstall-managed.out' && grep -q '卸载已完成；上述 macOS 托管空容器不属于 WorkBuddy 数据' '$WORK/uninstall-managed.out'"

echo "== 静态新增防护 =="
check "macOS TCC 重置以目标用户身份执行" "grep -q '_as_user(\[\"tccutil\", \"reset\", \"All\", dom\], target_user)' '$SOURCE_FILE'"
check "历史清理已纳入 file-history/changes/blob_storage/Crashpad" "grep -q '(\"file-history\",' '$SOURCE_FILE' && grep -q '(\"changes-detail\",' '$SOURCE_FILE' && grep -q '(\"changes-index\",' '$SOURCE_FILE' && grep -q '(\"app/session/blob_storage\",' '$SOURCE_FILE' && grep -q '(\"app/Crashpad\",' '$SOURCE_FILE'"
check "卸载引擎包含已安装软件/Shell 环境变量/浏览器精准清理与 secure_delete" "grep -q 'def clean_chromium_profile' '$SOURCE_FILE' && grep -q 'def clean_firefox_logins' '$SOURCE_FILE' && grep -q 'def clean_safari' '$SOURCE_FILE' && grep -q 'def clean_shell_env_hits' '$SOURCE_FILE' && grep -q 'def _add_installed_software' '$SOURCE_FILE' && grep -q 'PRAGMA secure_delete=ON' '$SOURCE_FILE'"
check "卸载引擎显式覆盖 CodeBuddyExtension / .codebuddy / CrashReporter / /private/tmp，并支持删除套接字" "grep -q 'Application Support/CodeBuddyExtension' '$SOURCE_FILE' && grep -q 'low == \".codebuddy\"' '$SOURCE_FILE' && grep -q 'Application Support/CrashReporter' '$SOURCE_FILE' && grep -q 'Path(\"/private/tmp\")' '$SOURCE_FILE' && grep -q 'stat.S_ISDIR(st.st_mode)' '$SOURCE_FILE'"
check "关闭浏览器前有沙箱保护，避免测试误杀真实浏览器" "grep -q 'wbx_close_browsers()' '$SOURCE_FILE' && grep -q 'BOX_WORKBUDDY_TEST_ROOT:-' '$SOURCE_FILE'"

echo "== 帮助与参数 =="
clean_workbuddy_history --user > "$WORK/missing-user-c.out" 2>&1
check "历史清理 --user 缺值返回 2 且不误清当前用户" "[ $? -eq 2 ] && grep -q -- '--user 后面需要一个用户名' '$WORK/missing-user-c.out'"
clean_workbuddy_history --user= > "$WORK/empty-user-c.out" 2>&1
check "历史清理 --user= 空值返回 2" "[ $? -eq 2 ] && grep -q -- '--user 后面需要一个用户名' '$WORK/empty-user-c.out'"
purge_workbuddy_all --user > "$WORK/missing-user-u.out" 2>&1
check "彻底卸载 --user 缺值返回 2" "[ $? -eq 2 ] && grep -q -- '--user 后面需要一个用户名' '$WORK/missing-user-u.out'"
purge_workbuddy_all --user= > "$WORK/empty-user-u.out" 2>&1
check "彻底卸载 --user= 空值返回 2" "[ $? -eq 2 ] && grep -q -- '--user 后面需要一个用户名' '$WORK/empty-user-u.out'"
purge_workbuddy_all --help > "$WORK/help-u.out" 2>&1
check "卸载帮助包含菜单16、--dry-run 与删除范围" "[ $? -eq 0 ] && grep -q '彻底卸载 WorkBuddy（菜单 16）' '$WORK/help-u.out' && grep -q '\\-\\-dry-run' '$WORK/help-u.out'"
check "卸载帮助包含新开关与扩大后的清理范围" "grep -q '\-\-keep-browsers' '$WORK/help-u.out' && grep -q '\-\-keep-local-storage' '$WORK/help-u.out' && grep -q '\-\-keep-shell-env' '$WORK/help-u.out' && grep -q 'workbuddy-cli' '$WORK/help-u.out' && grep -q '浏览器' '$WORK/help-u.out' && grep -q 'copilot.tencent.com' '$WORK/help-u.out'"
clean_workbuddy_history --help > "$WORK/help-c.out" 2>&1
check "历史清理帮助包含菜单17、保留项与 --keep-workspace-files" "[ $? -eq 0 ] && grep -q '清理 WorkBuddy 历史项目（菜单 17）' '$WORK/help-c.out' && grep -q 'keep-workspace-files' '$WORK/help-c.out' && grep -q '会保留' '$WORK/help-c.out'"
clean_workbuddy_history --totally-unknown > "$WORK/unknown-c.out" 2>&1
check "历史清理未知参数返回 2" "[ $? -eq 2 ] && grep -q '未知参数' '$WORK/unknown-c.out'"
purge_workbuddy_all --totally-unknown > "$WORK/unknown-u.out" 2>&1
check "卸载未知参数返回 2" "[ $? -eq 2 ] && grep -q '未知参数' '$WORK/unknown-u.out'"

echo ""
echo "=============================================="
printf '通过 %d 项，失败 %d 项\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
