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
export DDY_INFINITE_USER="$(id -un)"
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
check "菜单提示范围已更新为 0-17" "grep -q '请选择 \\[0-17\\]' '$SOURCE_FILE'"

# 所有会退出/重启/动 LaunchAgent 的宿主操作换成记录桩；沙箱根使引擎只处理假文件。
CLOSE_CALLS=0
LAUNCH_CALLS=0
WATCH_REMOVE_CALLS=0
ddy_close_workbuddy() { CLOSE_CALLS=$((CLOSE_CALLS + 1)); return 0; }
ddy_launch_workbuddy() { LAUNCH_CALLS=$((LAUNCH_CALLS + 1)); return 0; }
ddy_watch_remove() { WATCH_REMOVE_CALLS=$((WATCH_REMOVE_CALLS + 1)); return 0; }

echo "== 构建隔离 WorkBuddy 全量痕迹夹具 =="
W="$HOME/.workbuddy"
mkdir -p "$W"/{projects/Users-test-WorkBuddy-demo,sessions,workspace/sessions/demo,file-history/demo,changes-detail/demo,changes-index,user-display,file-tree-manifests/trees,plans,memory,shell-snapshots,attachment-staging,editor-sdk-backup/editor-backups-v1,editor-sdk-static-cache,audit-log,logs/database,cache/conversation-product-spill,app/data,app/attachment-staging,app/CodeCache,app/Crashpad/pending,app/cache/experts,app/session/Cache/Cache_Data,app/session/'Code Cache',app/session/GPUCache,app/session/DawnGraphiteCache,app/session/DawnWebGPUCache,app/session/'Shared Dictionary',app/session/'Session Storage',app/session/'Service Worker',app/session/blob_storage,app/session/'Local Storage'/leveldb,plugins,skills/my-skill,wb-patcher-guard,auth,storage/user-demo/global,user-demo-personal,appearance-resources/theme-demo}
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
printf 'UNRELATED_TEMP_KEEP\n' > "$ROOT/tmp/keep.tmp"
printf 'SYSTEM_SHARED_WORKBUDDY_SHOULD_GO\n' > "$ROOT/Users/Shared/WorkBuddyCrash.log"
printf 'SYSTEM_SHARED_UNRELATED_KEEP\n' > "$ROOT/Users/Shared/unrelated.log"
printf 'SFL_KEEP_FOR_CLEAN_HISTORY\n' > "$HOME/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments/com.tencent.workbuddy.mac.sfl4"

echo "== 菜单17 历史清理：只读预演 =="
clean_workbuddy_history --dry-run > "$WORK/history-dry.out" 2>&1
HD_RC=$?
check "历史清理 --dry-run 返回成功" "[ '$HD_RC' -eq 0 ]" "rc=$HD_RC"
check "预演列出会话/项目/日志/缓存类别" "grep -q '会话记录与项目对话' '$WORK/history-dry.out' && grep -q 'operation\|审计日志' '$WORK/history-dry.out' && grep -q '运行/会话日志' '$WORK/history-dry.out'"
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
for rel in projects sessions workspace file-history changes-detail changes-index user-display file-tree-manifests plans memory shell-snapshots attachment-staging editor-sdk-backup editor-sdk-static-cache audit-log logs cache app/attachment-staging app/CodeCache app/Crashpad app/cache 'app/session/Cache' 'app/session/Code Cache' 'app/session/GPUCache' 'app/session/DawnGraphiteCache' 'app/session/DawnWebGPUCache' 'app/session/Shared Dictionary' 'app/session/Session Storage' 'app/session/blob_storage' 'app/session/Service Worker'; do
    if [ -d "$W/$rel" ] && [ -z "$(find "$W/$rel" -mindepth 1 -print -quit 2>/dev/null)" ]; then
        PASS=$((PASS + 1))
    else
        bad "历史目录未清空: $rel"
    fi
done
ok "所有会话/项目/日志/缓存目录已清空（目录保留）"
check "侧边栏列表快照与 expert-history 已删除" "[ ! -e '$W/109d5399-5b7e-4cf4-91c9-500705d782b6/sidebar-list-snapshot.json' ] && [ ! -e '$W/app/data/expert-history.json' ]"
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

echo "== 菜单16 彻底卸载：只读预演与拒绝非交互未确认 =="
# 历史已清空后再登记一次外部工作区，专门验证卸载阶段“解除登记但不误删外部代码目录”的提示。
python3 - "$W/workbuddy.db" "$ROOT/external-mycode" <<'PYFIXTURE'
import sqlite3, sys
conn = sqlite3.connect(sys.argv[1]); conn.execute('INSERT OR REPLACE INTO workspaces VALUES (?, ?)', (sys.argv[2], 300)); conn.commit(); conn.close()
PYFIXTURE
purge_workbuddy_all --dry-run > "$WORK/uninstall-dry.out" 2>&1
UD_RC=$?
check "彻底卸载 --dry-run 返回成功" "[ '$UD_RC' -eq 0 ]" "rc=$UD_RC"
check "预演列出应用本体/WorkBuddy数据/项目/Library缓存/LaunchAgent" "grep -q '应用程序包.*WorkBuddy.app' '$WORK/uninstall-dry.out' && grep -q '用户目录 (.workbuddy)' '$WORK/uninstall-dry.out' && grep -q 'Workbuddy开启无限N 后台自动更新 LaunchAgent' '$WORK/uninstall-dry.out' && grep -q 'WorkBuddyPatcher' '$WORK/uninstall-dry.out' && grep -q '应用缓存' '$WORK/uninstall-dry.out'"
check "预演列出外部目录但声明不删" "grep -q '安全提示' '$WORK/uninstall-dry.out' && grep -q '$ROOT/external-mycode' '$WORK/uninstall-dry.out'"
check "预演不关闭客户端、不删任何内容" "[ '$CLOSE_CALLS' -eq '$CLOSE_BEFORE' ] && [ -s '$ROOT/Applications/WorkBuddy.app/Contents/Info.plist' ] && [ -s '$W/settings.json' ] && [ -s '$HOME/.local/share/fuwuqi/ddy-infinite-n/cache.bin' ]"
purge_workbuddy_all </dev/null > "$WORK/uninstall-notty.out" 2>&1
check "非交互未 --yes 时拒绝卸载，应用与密钥仍在" "[ $? -ne 0 ] && grep -q '需要交互确认' '$WORK/uninstall-notty.out' && [ -s '$ROOT/Applications/WorkBuddy.app/Contents/Info.plist' ] && [ -s '$W/auth/workbuddy-desktop.info' ]"

echo "== 菜单16 彻底卸载：正式执行与复检 =="
purge_workbuddy_all --yes > "$WORK/uninstall.out" 2>&1
UN_RC=$?
check "彻底卸载执行返回成功" "[ '$UN_RC' -eq 0 ]" "rc=$UN_RC"
check "卸载前停止 WorkBuddy 并移除 Workbuddy开启无限N 后台守护" "[ '$CLOSE_CALLS' -eq $((CLOSE_BEFORE + 1)) ] && [ '$WATCH_REMOVE_CALLS' -eq 1 ]"
check "输出删除统计与复检通过" "grep -q '已删除 .*WorkBuddy' '$WORK/uninstall.out' && grep -q '复检通过：未发现 WorkBuddy' '$WORK/uninstall.out'"
check "应用本体、~/Applications 副本、废纸篓副本全部删除" "[ ! -e '$ROOT/Applications/WorkBuddy.app' ] && [ ! -e '$HOME/Applications/WorkBuddy AI.app' ] && [ ! -e '$HOME/.Trash/WorkBuddy.app' ]"
check "~/.workbuddy*（含 API/auth/项目/设置）全部删除" "[ ! -e '$W' ] && [ ! -e '$HOME/.workbuddy-key-fallback' ] && [ ! -e '$HOME/.workbuddy-key-fallback-dir' ]"
check "~/WorkBuddy 项目目录全部删除" "[ ! -e '$HOME/WorkBuddy' ]"
for rel in "Application Support/com.tencent.workbuddy.mac" "Application Support/WorkBuddyPatcher" "Application Support/WorkBuddy" "Caches/com.tencent.workbuddy.mac" "HTTPStorages/com.tencent.workbuddy.mac" "WebKit/com.tencent.workbuddy.mac" "Containers/com.tencent.workbuddy.mac.WechatShare" "Application Scripts/com.tencent.workbuddy.mac.WechatShare" "Preferences/com.tencent.workbuddy.mac.plist" "Logs/WorkBuddy" "Saved Application State/com.tencent.workbuddy.mac.savedState" "LaunchAgents/com.fuwuqi.ddy-infinite-n.plist" "Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments/com.tencent.workbuddy.mac.sfl4"; do
    if [ ! -e "$HOME/Library/$rel" ]; then PASS=$((PASS + 1)); else bad "Library 残留: $rel"; fi
done
ok "~/Library 下 WorkBuddy/com.tencent.workbuddy*/WorkBuddyPatcher/最近文稿/LaunchAgent 全部删除"
check "Workbuddy开启无限N 工具缓存与状态在彻底卸载时删除" "[ ! -e '$HOME/.local/share/fuwuqi/ddy-infinite-n' ] && [ ! -e '$HOME/.local/state/fuwuqi/ddy-infinite-n' ]"
check "临时套接字与 /Users/Shared 的 WorkBuddy 日志删除" "[ ! -e '$ROOT/tmp/workbuddy-sandbox-center-123' ] && [ ! -e '$ROOT/Users/Shared/WorkBuddyCrash.log' ]"
check "无关应用/用户文件/外部原始代码/系统共享文件/临时文件完整保留" "grep -q 'OTHER_APP_KEEP' '$ROOT/Applications/Other.app/Contents/keep.txt' && grep -q 'UNRELATED_HOME_FILE_KEEP' '$HOME/notes.txt' && grep -q 'EXTERNAL_USER_CODE_KEEP' '$ROOT/external-mycode/keep.txt' && grep -q 'UNRELATED_PREFS_KEEP' '$HOME/Library/Preferences/com.apple.unrelated.plist' && grep -q 'SYSTEM_SHARED_UNRELATED_KEEP' '$ROOT/Users/Shared/unrelated.log' && grep -q 'UNRELATED_TEMP_KEEP' '$ROOT/tmp/keep.tmp'"
check "外部目录保留在输出提示中" "grep -q '不属于 WorkBuddy 数据，按安全策略未删除' '$WORK/uninstall.out' && grep -q '$ROOT/external-mycode' '$WORK/uninstall.out'"
purge_workbuddy_all --dry-run > "$WORK/uninstall-clean-again.out" 2>&1
check "卸载后复扫：已是未安装状态" "[ $? -eq 0 ] && grep -q '已是未安装状态' '$WORK/uninstall-clean-again.out'"

echo "== 静态新增防护 =="
check "macOS TCC 重置以目标用户身份执行" "grep -q '_as_user(\[\"tccutil\", \"reset\", \"All\", dom\], target_user)' '$SOURCE_FILE'"
check "历史清理已纳入 file-history/changes/blob_storage/Crashpad" "grep -q '(\"file-history\",' '$SOURCE_FILE' && grep -q '(\"changes-detail\",' '$SOURCE_FILE' && grep -q '(\"changes-index\",' '$SOURCE_FILE' && grep -q '(\"app/session/blob_storage\",' '$SOURCE_FILE' && grep -q '(\"app/Crashpad\",' '$SOURCE_FILE'"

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
