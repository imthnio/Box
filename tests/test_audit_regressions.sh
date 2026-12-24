#!/bin/bash
# 全面体检回归（2026-12-20）：域名边界精准匹配、DSH_HOME 与默认工作区重叠保护、
# 只读预演不自动安装 Python，以及 codex-clean --dry-run 在终端里不再询问用户名。
set -u

BOX_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE_FILE="$BOX_ROOT/install.sh"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/box-audit-tests.XXXXXX")" || exit 1
WORK="$(cd "$WORK" && pwd -P)" || exit 1
trap 'rm -rf "$WORK"' EXIT

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf '  \033[32mPASS\033[0m %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf '  \033[31mFAIL\033[0m %s\n' "$1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1${3:+ -- $3}"; fi; }

bash -n "$SOURCE_FILE" || { echo "install.sh syntax error"; exit 1; }

export HOME="$WORK/home"
export TMPDIR="$WORK/tmp"
mkdir -p "$HOME" "$TMPDIR"
# shellcheck source=/dev/null
source "$SOURCE_FILE"

echo "== Linux 磁盘列表只解析设备字段，查询失败时停止 =="
(
    lsblk() {
        case "$*" in
            *" -P "*)
                printf '%s\n' 'NAME="sdb" SIZE="32G" MODEL="USB $(touch unexpected)" TRAN="usb" RM="1" TYPE="disk" RO="0" HOTPLUG="1"'
                for dev in sdc sdd sde; do
                    printf 'NAME="%s" SIZE="64G" MODEL="Test" TRAN="usb" RM="1" TYPE="disk" RO="0" HOTPLUG="1"\n' "$dev"
                done ;;
            */dev/sdc) echo /boot/efi ;;
            */dev/sdd) return 1 ;;
            */dev/sde) echo / ;;
            *) echo /media/usb ;;
        esac
    }
    cd "$WORK" || exit 1
    usb_list_devices_linux && [ "${#USB_DEVS[@]}" -eq 1 ] && [ "${USB_DEVS[0]}" = sdb ] && [ ! -e unexpected ]
) && ok "设备名称不执行，系统盘和状态不明的磁盘被排除" || bad "磁盘列表过滤失败"

(
    self_update_if_installed() { : > "$WORK/unwanted-update"; }
    install_shortcut() { : > "$WORK/unwanted-shortcut"; }
    manage_agy_infinite_n() { [ "$1" = --status ]; }
    main agy-n --status && [ ! -e "$WORK/unwanted-update" ] && [ ! -e "$WORK/unwanted-shortcut" ]
) && ok "只读查询不下载或安装快捷命令" || bad "只读查询发生写入"

echo "== 静态接线 =="
check "ensure_python3 支持 --no-install 只读保护" "grep -q 'ensure_python3 --no-install' '$SOURCE_FILE' && grep -q '只读扫描/预演不会自动安装软件' '$SOURCE_FILE'"
check "两套引擎均使用主机名边界匹配函数" "[ \"\$(grep -c 'def _domain_boundary_hit' '$SOURCE_FILE')\" -eq 2 ]"
check "两套 SQLite 清理都注册 box_host_matches" "[ \"\$(grep -c 'conn.create_function(' '$SOURCE_FILE')\" -ge 2 ] && [ \"\$(grep -c 'box_host_matches' '$SOURCE_FILE')\" -ge 4 ]"
check "DSH 引擎拒绝 DSH_HOME 与默认工作区重叠" "grep -q '与默认工作区' '$SOURCE_FILE'"

echo "== 提取引擎 =="
wbx_make_engine > "$WORK/wb_engine.py" || { echo "无法生成 WorkBuddy 引擎"; exit 1; }
python3 - "$SOURCE_FILE" "$WORK/codex_engine.py" "$WORK/dsh_engine.py" <<'PY'
import re, sys
src = open(sys.argv[1], encoding="utf-8").read()
for tag, out in (("PY_CODEX_PURGE_ENGINE", sys.argv[2]), ("PY_DSH_CLEAN_ENGINE", sys.argv[3])):
    m = re.search(r"cat >\"\$engine_py\" <<'" + tag + r"'\n(.*?)\n" + tag + r"\n", src, re.S)
    assert m, tag
    open(out, "w", encoding="utf-8").write(m.group(1) + "\n")
PY
python3 -m py_compile "$WORK/wb_engine.py" "$WORK/codex_engine.py" "$WORK/dsh_engine.py"

echo "== 域名边界精准匹配（WorkBuddy / Codex） =="
python3 - "$WORK" > "$WORK/boundary.out" 2>&1 <<'PY'
import importlib.util, os, sqlite3, sys
from pathlib import Path

work = sys.argv[1]

def load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod

wb = load(os.path.join(work, "wb_engine.py"), "wb_engine")
cx = load(os.path.join(work, "codex_engine.py"), "codex_engine")

wb_cases = {
    "https://app.workbuddy.cn/x": True,
    "https://workbuddy.cn.evil.com/": False,
    "https://myworkbuddy.cn/": False,
    "https://not-codebuddy.ai/": False,
    "https://codebuddy.ai:443/": True,
    "https_workbuddy.cn_443": True,
    "workbuddy.cn": True,
    ".workbuddy.cn": True,
    "https://evil.com/?u=workbuddy.cn": False,
    "https://evil.com/workbuddy.cn/x": False,
    "wss://workbuddy.cn/socket": True,
    "https://workbuddy.cn@evil.com/": False,
}
cx_cases = {
    "https://chatgpt.com/": True,
    "https://api.openai.com/v1": True,
    "https://chatgpt.com.evil.cn/": False,
    "https://mychatgpt.com/": False,
    "https_oaistatic.com_443": True,
    "https://notopenai.com": False,
    "https://chatgpt.com@evil.com/": False,
}
for mod, cases in ((wb, wb_cases), (cx, cx_cases)):
    bad = [(t, mod.host_matches(t), exp) for t, exp in cases.items() if mod.host_matches(t) != exp]
    print(("OK_DOMAIN " if not bad else "FAIL_DOMAIN ") + mod.__name__ + ("" if not bad else " " + repr(bad)))

wb_rows = [
    ("app.workbuddy.cn", "hit1"),
    (".workbuddy.cn", "hit2"),
    ("workbuddy.cn.evil.com", "keep1"),
    ("myworkbuddy.cn", "keep2"),
    ("workbuddy.cn", "hit3"),
    ("https://evil.com/?u=workbuddy.cn", "keep3"),
]
cx_rows = [
    ("api.openai.com", "hit1"),
    (".chatgpt.com", "hit2"),
    ("chatgpt.com.evil.cn", "keep1"),
    ("mychatgpt.com", "keep2"),
    ("chatgpt.com", "hit3"),
    ("https://evil.com/?u=openai.com", "keep3"),
]
for mod, name, rows in ((wb, "wb", wb_rows), (cx, "cx", cx_rows)):
    db = os.path.join(work, name + "_cookies.sqlite")
    conn = sqlite3.connect(db)
    conn.execute("CREATE TABLE cookies(host_key TEXT, name TEXT)")
    conn.executemany("INSERT INTO cookies VALUES (?,?)", rows)
    conn.commit()
    conn.close()
    n, err = mod.sqlite_clean_table(Path(db), [("cookies", ["host_key"])], True)
    print(("OK_SQL_DRYRUN " if n == 3 and not err else "FAIL_SQL_DRYRUN ") + name + f" n={n} err={err}")
    n2, err2 = mod.sqlite_clean_table(Path(db), [("cookies", ["host_key"])], False)
    conn = sqlite3.connect(db)
    left = sorted(r[0] for r in conn.execute("SELECT host_key FROM cookies"))
    conn.close()
    expect = sorted(k for k, v in rows if v.startswith("keep"))
    print(("OK_SQL_DELETE " if n2 == 3 and not err2 and left == expect else "FAIL_SQL_DELETE ") + name + f" n={n2} left={left} err={err2}")
PY
cat "$WORK/boundary.out"
check "WorkBuddy 引擎按主机名边界匹配（子域命中，evil/路径/参数不命中）" "grep -q '^OK_DOMAIN wb_engine$' '$WORK/boundary.out'"
check "Codex 引擎按主机名边界匹配（子域命中，mychatgpt/伪造后缀不命中）" "grep -q '^OK_DOMAIN codex_engine$' '$WORK/boundary.out'"
check "WorkBuddy SQLite 预演与删除均只命中 3 条真实域名行" "grep -q '^OK_SQL_DRYRUN wb n=3 err=$' '$WORK/boundary.out' && grep -q '^OK_SQL_DELETE wb n=3 ' '$WORK/boundary.out'"
check "Codex SQLite 预演与删除均只命中 3 条真实域名行" "grep -q '^OK_SQL_DRYRUN cx n=3 err=$' '$WORK/boundary.out' && grep -q '^OK_SQL_DELETE cx n=3 ' '$WORK/boundary.out'"

echo "== DSH_HOME 与默认工作区重叠保护 =="
DSH_SB="$WORK/dsh-home"
mkdir -p "$DSH_SB/Documents/deepseek-harness/default-workspace/proj" \
    "$DSH_SB/Documents/deepseek-harness/.dsh/plugins/dsh-infinite-gen-n" \
    "$DSH_SB/Documents/deepseek-harness/.dsh/profiles/desktop"
printf 'API_KEEP\n' > "$DSH_SB/Documents/deepseek-harness/.dsh/.credentials.yaml"
printf 'PLUGIN_KEEP\n' > "$DSH_SB/Documents/deepseek-harness/.dsh/plugins/dsh-infinite-gen-n/package.json"
printf 'PROJ\n' > "$DSH_SB/Documents/deepseek-harness/default-workspace/proj/a.txt"
python3 "$WORK/dsh_engine.py" scan "$(id -un)" "$DSH_SB" "$DSH_SB/Documents/deepseek-harness/.dsh" Darwin > "$WORK/dsh-overlap-scan.out" 2>&1
SCAN_RC=$?
check "重叠时只读扫描直接拒绝（返回 2，不列删除计划）" "[ '$SCAN_RC' -eq 2 ] && grep -q '重叠' '$WORK/dsh-overlap-scan.out' && ! grep -q '待清理内容' '$WORK/dsh-overlap-scan.out'"
python3 "$WORK/dsh_engine.py" clean "$(id -un)" "$DSH_SB" "$DSH_SB/Documents/deepseek-harness/.dsh" Darwin > "$WORK/dsh-overlap-clean.out" 2>&1
CLEAN_RC=$?
check "重叠时清理被拒绝，凭证/插件/项目文件均未删除" "[ '$CLEAN_RC' -eq 2 ] && [ -f '$DSH_SB/Documents/deepseek-harness/.dsh/.credentials.yaml' ] && [ -f '$DSH_SB/Documents/deepseek-harness/.dsh/plugins/dsh-infinite-gen-n/package.json' ] && [ -f '$DSH_SB/Documents/deepseek-harness/default-workspace/proj/a.txt' ]"
python3 "$WORK/dsh_engine.py" scan "$(id -un)" "$DSH_SB" "$DSH_SB/.dsh" Darwin > "$WORK/dsh-normal.out" 2>&1
check "正常 DSH_HOME（~/.dsh）不受重叠保护误伤，仍可正常扫描" "grep -q 'DSH 目录' '$WORK/dsh-normal.out' && ! grep -q '重叠' '$WORK/dsh-normal.out'"

echo "== 只读预演不触发 Python 自动安装 =="
PYHOME="$WORK/pyhome"
mkdir -p "$PYHOME"
WB_INSTALL_FLAG="$WORK/WB_INSTALL_CALLED"
ddy_target_user() { id -un; }
ddy_target_home() { printf '%s\n' "$PYHOME"; }
ddy_find_python() { return 1; }
ddy_install_python() { : > "$WB_INSTALL_FLAG"; return 1; }
purge_workbuddy_all --dry-run --user "$(id -un)" > "$WORK/wb-uninstall-dry.out" 2>&1
RC_U=$?
clean_workbuddy_history --dry-run --user "$(id -un)" > "$WORK/wb-clean-dry.out" 2>&1
RC_C=$?
check "wb-uninstall --dry-run 缺 Python 时只报错返回 1，不调用安装" "[ '$RC_U' -eq 1 ] && [ ! -e '$WB_INSTALL_FLAG' ] && grep -q '只读预演不会自动安装软件' '$WORK/wb-uninstall-dry.out'"
check "wb-clean --dry-run 缺 Python 时只报错返回 1，不调用安装" "[ '$RC_C' -eq 1 ] && [ ! -e '$WB_INSTALL_FLAG' ] && grep -q '只读预演不会自动安装软件' '$WORK/wb-clean-dry.out'"

PY_CALLS=""
ensure_python3() { PY_CALLS="$*"; return 1; }
user_home_dir() { printf '%s\n' "$HOME"; }

PY_CALLS=""; clean_ai_clients --scan >/dev/null 2>&1
check "clean_ai_clients --scan 只读：以 --no-install 检查 Python" "[ \"$PY_CALLS\" = '--no-install' ]"
PY_CALLS=""; clean_system_junk --scan >/dev/null 2>&1
check "clean_system_junk --scan 只读：以 --no-install 检查 Python" "[ \"$PY_CALLS\" = '--no-install' ]"
PY_CALLS=""; clean_system_junk --top >/dev/null 2>&1
check "clean_system_junk --top 只读：以 --no-install 检查 Python" "[ \"$PY_CALLS\" = '--no-install' ]"
PY_CALLS=""; clean_system_junk --safe >/dev/null 2>&1
check "clean_system_junk --safe 属清理：仍可正常安装 Python" "[ -z \"$PY_CALLS\" ]"
PY_CALLS=""; clean_dsh_chats --dry-run --user "$(id -un)" --home "$HOME/.dsh" >/dev/null 2>&1
check "dsh-clean --dry-run 只读：以 --no-install 检查 Python" "[ \"$PY_CALLS\" = '--no-install' ]"
PY_CALLS=""; purge_codex_all --dry-run --user "$(id -un)" >/dev/null 2>&1
check "codex-clean --dry-run 只读：以 --no-install 检查 Python" "[ \"$PY_CALLS\" = '--no-install' ]"

echo "== codex-clean --dry-run 在终端里不再询问用户名 =="
python3 - "$BOX_ROOT" "$WORK" > "$WORK/pty.out" 2>&1 <<'PY'
import os, pty, select, signal, sys, time

root, work = sys.argv[1], sys.argv[2]
env = dict(os.environ)
env["HOME"] = os.path.join(work, "ptyhome")
os.makedirs(env["HOME"], exist_ok=True)
pid, fd = pty.fork()
if pid == 0:
    os.chdir(root)
    os.execvpe(
        "bash",
        ["bash", "-c", "source ./install.sh; ensure_python3(){ echo READONLY_PY_STOP; return 1; }; purge_codex_all --dry-run"],
        env,
    )
out = b""
deadline = time.time() + 8
while time.time() < deadline:
    r, _, _ = select.select([fd], [], [], 0.2)
    if r:
        try:
            chunk = os.read(fd, 4096)
        except OSError:
            break
        if not chunk:
            break
        out += chunk
        if b"READONLY_PY_STOP" in out:
            break
text = out.decode("utf-8", "ignore")
print("PROMPTED" if "要清理哪个用户" in text else "NO_PROMPT")
print("REACHED_END" if "READONLY_PY_STOP" in text else "NO_END")
try:
    os.kill(pid, signal.SIGKILL)
    os.waitpid(pid, 0)
except Exception:
    pass
PY
cat "$WORK/pty.out"
check "伪终端下 codex-clean --dry-run 直接完成，不出现用户名询问" "grep -q '^NO_PROMPT$' '$WORK/pty.out' && grep -q '^REACHED_END$' '$WORK/pty.out'"

echo ""
echo "=============================================="
printf '通过 %d 项，失败 %d 项\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
