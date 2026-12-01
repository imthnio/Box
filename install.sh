#!/bin/bash
# toolbox-onekey-begin
#======================================================================
# 服务器工具箱
#----------------------------------------------------------------------
# 在 Linux 服务器上打开一个中文菜单：
#   1. 检测这台机器的配置、硬盘和网速
#   2. 只有密钥、没有密码时，给系统账号设一个登录密码
#   3. 配置反重力 CLI（始终批准 / 选模型与思考档 / 工作中立即发送 / 底部实时额度栏）
#   4–9. 还没写，先占着位置
#
# 第 2 项只改系统账号的密码，用来进服务商网页控制台，或在本机 su、sudo。
# SSH 配置保持原样，原来用密钥登录就还用密钥。
#
# 一键运行：复制 README 里的命令。
# 不要用 管道 | bash 的方式运行，否则进不了交互菜单。
#
# 装好之后，终端输入 fuwuqi 打开菜单。
#======================================================================

set -u

SHORTCUT="/usr/local/bin/fuwuqi"
IO_FILE=""
ERR_FILE=""

cleanup_io() {
    [ -n "${IO_FILE:-}" ] && rm -f "$IO_FILE"
    [ -n "${ERR_FILE:-}" ] && rm -f "$ERR_FILE"
    IO_FILE=""
    ERR_FILE=""
}
trap 'cleanup_io; exit 130' INT
trap 'cleanup_io; exit 143' TERM

C_RED='\033[0;31m'; C_GREEN='\033[0;32m'; C_YELLOW='\033[1;33m'; C_BLUE='\033[0;34m'; C_NC='\033[0m'

say_ok()   { printf '%b✓ %s%b\n' "$C_GREEN" "$*" "$C_NC"; }
say_info() { printf '%b%s%b\n' "$C_BLUE" "$*" "$C_NC"; }
say_warn() { printf '%b⚠ %s%b\n' "$C_YELLOW" "$*" "$C_NC"; }
say_err()  { printf '%b✗ %s%b\n' "$C_RED" "$*" "$C_NC" >&2; }

need_root() {
    if [ "$(id -u)" -ne 0 ]; then
        say_err "请用 root 运行，或：sudo fuwuqi"
        exit 1
    fi
}

# 把脚本复制到 /usr/local/bin/fuwuqi。管道方式运行时 $0 不是文件，跳过。
install_shortcut() {
    local sc_dir tmp updated=0
    case "$0" in
        /dev/fd/*|/proc/self/fd/*) return 0 ;;
    esac
    [ -f "$0" ] || return 0
    if [ -e "$SHORTCUT" ] && [ "$0" -ef "$SHORTCUT" ]; then
        return 0
    fi
    if [ -f "$SHORTCUT" ] && command -v cmp >/dev/null 2>&1 && cmp -s "$0" "$SHORTCUT"; then
        return 0
    fi
    [ -f "$SHORTCUT" ] && updated=1
    sc_dir="$(dirname "$SHORTCUT")"
    mkdir -p "$sc_dir" || { say_warn "无法创建 ${sc_dir}，本次跳过快捷命令"; return 1; }
    tmp="$(mktemp "${sc_dir}/.fuwuqi.XXXXXX")" || { say_warn "无法创建快捷命令"; return 1; }
    if cp "$0" "$tmp" && chmod 755 "$tmp" && mv -f "$tmp" "$SHORTCUT"; then
        if [ "$updated" -eq 1 ]; then
            say_ok "快捷命令已更新：输入 fuwuqi 打开菜单"
        else
            say_ok "快捷命令已创建：以后直接输入 fuwuqi 打开菜单"
        fi
    else
        rm -f "$tmp"
        say_warn "快捷命令没有装上，仍可继续用这次的脚本"
        return 1
    fi
}

pause() {
    local _
    read -rp "按回车返回…" _ || return 1
}

# 问一句。第二个参数是 1 时空回车当同意。
# 返回 0 同意，1 拒绝，2 输入结束。
ask_yes() {
    local prompt="$1" default_yes="${2:-0}" ans=""
    read -rp "$prompt" ans || return 2
    case "$ans" in
        y|Y|yes|YES) return 0 ;;
        n|N|no|NO) return 1 ;;
        "")
            [ "$default_yes" -eq 1 ]
            return
            ;;
        *) return 1 ;;
    esac
}

# ==================== 1. 检测服务器配置 ====================
check_server() {
    local os="" cpu_model="" cores="" mem="" disk="" ip="" region="" io="" errfile="" speed=""

    say_info "开始体检。硬盘测试大约写 128MB，下载约 50MB、上传约 20MB，请稍等。"
    echo "========== 服务器全能体检 =========="

    if [ -r /etc/os-release ]; then
        os="$(grep -m1 '^PRETTY_NAME=' /etc/os-release | cut -d= -f2 | tr -d '"')"
    fi
    [ -n "$os" ] || os="未知"
    echo "操作系统：${os}"
    echo "CPU 架构：$(uname -m)"

    if command -v lscpu >/dev/null 2>&1; then
        cpu_model="$(LC_ALL=C lscpu | awk -F: '/Model name/{gsub(/^[ \t]+/,"",$2);print $2;exit}')"
    else
        cpu_model="缺少 lscpu"
    fi
    [ -n "$cpu_model" ] || cpu_model="未知"
    echo "CPU 型号：${cpu_model}"

    if command -v nproc >/dev/null 2>&1; then
        cores="$(nproc) 核"
    else
        cores="缺少 nproc"
    fi
    echo "CPU 核心：${cores}"

    if command -v free >/dev/null 2>&1; then
        mem="$(LC_ALL=C free -h | awk '/^Mem:/{ avail=$7; if (avail=="") avail=$4; print "总计 "$2"，已用 "$3"，可用 "avail }')"
    fi
    [ -n "$mem" ] || mem="获取失败"
    echo "运行内存：${mem}"

    if command -v df >/dev/null 2>&1; then
        disk="$(LC_ALL=C df -h / | awk 'NR==2{print "总计 "$2"，已用 "$3"，剩余 "$4"（已用 "$5"）"}')"
    fi
    [ -n "$disk" ] || disk="获取失败"
    echo "系统硬盘：${disk}"

    echo -n "硬盘读写："
    if ! command -v dd >/dev/null 2>&1; then
        echo "缺少 dd"
    else
        io="/tmp/test_io.$$"
        IO_FILE="$io"
        errfile="$(mktemp /tmp/test_io_err.XXXXXX)" || errfile=""
        ERR_FILE="$errfile"
        # 优先 fdatasync，把真正写进硬盘的速度算进去。老系统不认这个参数时再重测一次。
        if [ -n "$errfile" ] && LC_ALL=C dd if=/dev/zero of="$io" bs=64k count=2048 conv=fdatasync >"$errfile" 2>&1; then
            :
        elif [ -n "$errfile" ] && LC_ALL=C dd if=/dev/zero of="$io" bs=64k count=2048 >"$errfile" 2>&1; then
            :
        fi
        if [ -n "$errfile" ] && [ -s "$errfile" ]; then
            speed="$(tail -n 1 "$errfile" | awk -F', ' '{ print $NF }')"
            case "$speed" in
                */s*) printf '%s\n' "$speed" ;;
                *) echo "测速失败" ;;
            esac
        else
            echo "测速失败"
        fi
        rm -f "$io"
        [ -n "$errfile" ] && rm -f "$errfile"
        IO_FILE=""
        ERR_FILE=""
    fi

    if command -v curl >/dev/null 2>&1; then
        ip="$(curl -s4 --max-time 5 ifconfig.me || true)"
    fi
    [ -n "$ip" ] || ip="获取失败"
    echo "公网 IP ：${ip}"

    if command -v curl >/dev/null 2>&1; then
        region="$(curl -s4 --max-time 5 'http://ip-api.com/line/?fields=country,city&lang=zh-CN' || true)"
        if [ -n "$region" ]; then
            if command -v paste >/dev/null 2>&1; then
                region="$(printf '%s\n' "$region" | paste -sd ' ' -)"
            else
                region="$(printf '%s\n' "$region" | awk 'NR>1{printf " "} {printf "%s"}')"
            fi
        fi
    fi
    [ -n "$region" ] || region="获取失败"
    echo "所在地区：${region}"

    echo -n "下载网速："
    if ! command -v curl >/dev/null 2>&1; then
        echo "缺少 curl"
    else
        curl -s -o /dev/null -w '%{speed_download}' --max-time 15 'https://speed.cloudflare.com/__down?bytes=50000000' \
            | awk '{
                if ($1+0 <= 0) { print "测速失败"; exit }
                printf "%.1f Mbps（约 %.1f MB/s）\n", $1*8/1000000, $1/1048576
              } END { if (NR==0) print "测速失败" }'
    fi

    echo -n "上传网速："
    if ! command -v curl >/dev/null 2>&1; then
        echo "缺少 curl"
    else
        head -c 20000000 /dev/zero | curl -s -o /dev/null -w '%{speed_upload}' --max-time 15 -X POST --data-binary @- 'https://speed.cloudflare.com/__up' \
            | awk '{
                if ($1+0 <= 0) { print "测速失败"; exit }
                printf "%.1f Mbps（约 %.1f MB/s）\n", $1*8/1000000, $1/1048576
              } END { if (NR==0) print "测速失败" }'
    fi
    echo "===================================="
}

# ==================== 2. 设置登录密码 ====================
# passwd -S 的第二列：P 已有密码，NP 没有密码，L 锁住了。
password_status() {
    local user="$1" line="" code="" hash=""
    if ! id "$user" >/dev/null 2>&1; then
        printf '%s\n' "missing"
        return 0
    fi
    line="$(passwd -S "$user" 2>/dev/null || true)"
    code="$(printf '%s\n' "$line" | awk 'NF>=2 { print $2; exit }')"
    case "$code" in
        P|NP|L)
            printf '%s\n' "$code"
            return 0
            ;;
    esac
    if [ -r /etc/shadow ]; then
        hash="$(awk -F: -v u="$user" '$1==u { print $2; exit }' /etc/shadow)"
        case "$hash" in
            "") printf '%s\n' "NP" ;;
            '!'|'*'|'!!'|'!*') printf '%s\n' "L" ;;
            '!'*|'*'*) printf '%s\n' "L" ;;
            *) printf '%s\n' "P" ;;
        esac
        return 0
    fi
    printf '%s\n' "unknown"
}

status_text() {
    case "$1" in
        P) printf '%s\n' "已经有密码" ;;
        NP) printf '%s\n' "没有密码" ;;
        L) printf '%s\n' "密码被锁住了，现在用不了" ;;
        missing) printf '%s\n' "没有这个用户" ;;
        *) printf '%s\n' "查不到" ;;
    esac
}

# 读 sshd 生效配置。读不到就输出空行。
ssh_setting() {
    local key="$1" val="" bin=""
    key="$(printf '%s' "$key" | tr 'A-Z' 'a-z')"
    if command -v sshd >/dev/null 2>&1; then
        bin="sshd"
    elif [ -x /usr/sbin/sshd ]; then
        bin="/usr/sbin/sshd"
    else
        printf '\n'
        return 0
    fi
    val="$("$bin" -T 2>/dev/null | awk -v k="$key" 'tolower($1)==k { print tolower($2); exit }' || true)"
    printf '%s\n' "$val"
}

ssh_text() {
    case "$1" in
        yes) printf '%s\n' "开启" ;;
        no) printf '%s\n' "关闭" ;;
        prohibit-password|without-password) printf '%s\n' "只允许密钥" ;;
        "") printf '%s\n' "没查到" ;;
        *) printf '%s\n' "$1" ;;
    esac
}

set_login_password() {
    local user="" pw="" ans_rc=0 shell="" ssh_pw="" root_login=""

    if [ ! -t 0 ]; then
        say_err "设置密码要在终端里输入，不能用管道运行。"
        return 1
    fi

    say_info "云服务器经常只给 SSH 密钥，系统账号没有密码。"
    say_info "没有密码时，服务商网页控制台进不去，su 也用不了。"
    say_info "这一步给账号设系统密码。SSH 配置保持原样，登录还是用原来的密钥。"
    echo ""

    read -rp "要给哪个用户设置密码？[默认 root]: " user || return 1
    user="$(printf '%s' "$user" | tr -d '[:space:]')"
    [ -n "$user" ] || user="root"
    case "$user" in
        *[!a-zA-Z0-9._-]*)
            say_err "用户名不合法：${user}"
            return 1
            ;;
    esac
    if ! id "$user" >/dev/null 2>&1; then
        say_err "没有这个用户：${user}。这次不会新建账号。"
        return 1
    fi

    pw="$(password_status "$user")"
    echo "账号 ${user}：$(status_text "$pw")"

    shell="$(awk -F: -v u="$user" '$1==u { print $NF; exit }' /etc/passwd)"
    case "$shell" in
        */nologin|*/false)
            say_warn "这个用户的登录壳是 ${shell}，网页控制台用这个用户可能进不去。"
            say_info "密码仍然可以留给 su 或 sudo。"
            ;;
    esac

    ssh_pw="$(ssh_setting passwordauthentication)"
    echo "SSH 密码登录：$(ssh_text "$ssh_pw")"
    if [ "$user" = "root" ]; then
        root_login="$(ssh_setting permitrootlogin)"
        echo "SSH 的 root：$(ssh_text "$root_login")"
    fi
    if [ "$pw" = "NP" ] || [ "$pw" = "L" ]; then
        if [ "$ssh_pw" = "no" ] || [ "$root_login" = "prohibit-password" ] || [ "$root_login" = "without-password" ]; then
            say_info "这台机器目前是密钥登录，这个账号还没有可用密码。"
        fi
    fi
    echo ""

    case "$pw" in
        P)
            ask_yes "这个用户已经有密码。要换成新的吗？[y/N]: " 0
            ;;
        NP|L)
            ask_yes "要现在给 ${user} 设置密码吗？[Y/n]: " 1
            ;;
        *)
            say_warn "查不到现在的密码状态，仍可以继续设置。"
            ask_yes "要继续吗？[y/N]: " 0
            ;;
    esac
    ans_rc=$?
    if [ "$ans_rc" -eq 2 ]; then
        return 1
    fi
    if [ "$ans_rc" -ne 0 ]; then
        say_info "没有修改"
        return 0
    fi

    say_info "接下来输入两次新密码，屏幕不显示字符，这是正常的。"
    say_info "太短或太简单时，系统会拒绝，换一个再试。"
    if ! passwd "$user"; then
        say_err "没有设置成功。"
        return 1
    fi

    # 有的系统设完新密码仍保持锁定，再解锁一次。锁住且背后没有旧密码时，这一步会失败，下面会再查状态。
    if [ "$(password_status "$user")" = "L" ]; then
        passwd -u "$user" >/dev/null 2>&1 || true
    fi

    pw="$(password_status "$user")"
    if [ "$pw" = "P" ]; then
        say_ok "已给 ${user} 设置密码。"
        say_info "这个密码用于服务商网页控制台、su、sudo。"
        say_info "SSH 配置保持原样，登录方式还是原来的密钥。"
        return 0
    fi
    say_warn "passwd 已执行，但账号状态仍是：$(status_text "$pw")"
    return 1
}

# ==================== 3. 配置反重力 CLI ====================
user_home_dir() {
    local user="$1" home=""
    if command -v getent >/dev/null 2>&1; then
        home="$(getent passwd "$user" 2>/dev/null | awk -F: '{ print $6; exit }')"
    fi
    if [ -z "$home" ] && [ -r /etc/passwd ]; then
        home="$(awk -F: -v u="$user" '$1==u { print $6; exit }' /etc/passwd)"
    fi
    printf '%s\n' "$home"
}

user_primary_group() {
    local user="$1"
    id -gn "$user" 2>/dev/null || id -g "$user" 2>/dev/null || printf '%s\n' "$user"
}

run_as_user() {
    local user="$1" cmd="$2"
    if [ "$(id -un)" = "$user" ]; then
        bash -c "$cmd"
    elif command -v sudo >/dev/null 2>&1; then
        sudo -u "$user" -H bash -c "$cmd"
    else
        su - "$user" -c "$cmd"
    fi
}

ensure_python3() {
    local ans_rc=0 run=""
    if command -v python3 >/dev/null 2>&1; then
        return 0
    fi
    say_warn "没有检测到 python3（写入配置和底部额度栏脚本需要 python3）。"
    ask_yes "现在自动安装 python3 吗？[Y/n]: " 1
    ans_rc=$?
    if [ "$ans_rc" -ne 0 ]; then
        say_info "未安装 python3，已取消。"
        return 1
    fi
    if [ "$(id -u)" -ne 0 ]; then
        if command -v sudo >/dev/null 2>&1; then
            run="sudo"
        else
            say_err "当前不是 root 且没有 sudo，请手动安装 python3 后重试。"
            return 1
        fi
    fi
    if command -v apk >/dev/null 2>&1; then
        $run apk add --no-cache python3
    elif command -v apt-get >/dev/null 2>&1; then
        $run env DEBIAN_FRONTEND=noninteractive apt-get update -qq && $run env DEBIAN_FRONTEND=noninteractive apt-get install -y python3
    elif command -v dnf >/dev/null 2>&1; then
        $run dnf install -y python3
    elif command -v yum >/dev/null 2>&1; then
        $run yum install -y python3
    elif command -v pacman >/dev/null 2>&1; then
        $run pacman -Sy --noconfirm python3
    elif command -v zypper >/dev/null 2>&1; then
        $run zypper --non-interactive install python3
    else
        say_err "识别不到包管理器，请手动安装 python3 后重试。"
        return 1
    fi
    command -v python3 >/dev/null 2>&1 || { say_err "python3 安装失败。"; return 1; }
    say_ok "python3 已安装。"
}

write_agy_statusline_script() {
    local dest="$1" tmp=""
    tmp="$(mktemp "${dest}.tmp.XXXXXX")" || return 1
    cat >"$tmp" <<'AGY_STATUSLINE_EOF'
#!/usr/bin/env python3
"""Antigravity CLI custom right-aligned real-time quota status line (5h + weekly)."""

import datetime
import json
import os
import re
import shutil
import subprocess
import sys
import time
import unicodedata
from pathlib import Path

CACHE_DIR = Path.home() / ".cache" / "antigravity-cli-statusline"
LAST_OK_FILE = CACHE_DIR / "last_ok.json"
META_FILE = CACHE_DIR / "refresh_meta.json"
LOCK_FILE = CACHE_DIR / "refresh.lock"

ACTIVE_INTERVAL = 30
IDLE_INTERVAL = 60

ANSI_RE = re.compile(r"\x1b\[[0-9;]*m")


def find_agy_bin() -> str:
    found = shutil.which("agy")
    if found:
        return found
    for candidate in (
        Path.home() / ".local" / "bin" / "agy",
        Path("/usr/local/bin/agy"),
        Path("/usr/bin/agy"),
    ):
        if candidate.is_file() and os.access(candidate, os.X_OK):
            return str(candidate)
    return "agy"


def display_width(text: str) -> int:
    clean = ANSI_RE.sub("", text)
    width = 0
    for ch in clean:
        if unicodedata.combining(ch):
            continue
        width += 2 if unicodedata.east_asian_width(ch) in ("F", "W") else 1
    return width


def read_json_file(path: Path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        return None


def write_json_atomic(path: Path, data: dict) -> None:
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_suffix(f".tmp.{os.getpid()}")
        tmp.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
        os.replace(tmp, path)
    except Exception:
        pass


def normalize_stdin_quota(quota_obj) -> dict:
    buckets = {}
    if not isinstance(quota_obj, dict):
        return buckets
    now = time.time()
    for bid, info in quota_obj.items():
        if not isinstance(info, dict):
            continue
        if info.get("disabled"):
            continue
        frac = info.get("remaining_fraction")
        if frac is None:
            continue
        try:
            frac = float(frac)
        except (TypeError, ValueError):
            continue
        buckets[bid] = {
            "remaining_fraction": max(0.0, min(1.0, frac)),
            "reset_time": info.get("reset_time") or "",
            "reset_in_seconds": info.get("reset_in_seconds"),
            "fetched_at": now,
        }
    return buckets


def parse_usage_command_json(raw: str) -> dict:
    data = json.loads(raw)
    groups = data.get("command", {}).get("data", {}).get("groups", [])
    buckets = {}
    now = time.time()
    for g in groups:
        for b in g.get("buckets", []):
            bid = b.get("id")
            frac = b.get("remaining_fraction")
            if not bid or frac is None:
                continue
            try:
                frac = float(frac)
            except (TypeError, ValueError):
                continue
            buckets[bid] = {
                "remaining_fraction": max(0.0, min(1.0, frac)),
                "reset_time": b.get("reset_time") or "",
                "window": b.get("window") or "",
                "fetched_at": now,
            }
    return buckets


def run_background_refresh() -> None:
    now = time.time()
    try:
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        if LOCK_FILE.exists():
            age = now - LOCK_FILE.stat().st_mtime
            if age < 45:
                return
        LOCK_FILE.write_text(str(os.getpid()), encoding="utf-8")
    except Exception:
        return

    meta = read_json_file(META_FILE) or {}
    meta["last_attempt"] = now
    write_json_atomic(META_FILE, meta)

    try:
        proc = subprocess.run(
            [find_agy_bin(), "-p", "/usage", "--output-format", "json"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=35,
            check=False,
        )
        if proc.returncode == 0 and proc.stdout.strip():
            buckets = parse_usage_command_json(proc.stdout)
            if buckets:
                prev = read_json_file(LAST_OK_FILE) or {}
                write_json_atomic(
                    LAST_OK_FILE,
                    {
                        "buckets": buckets,
                        "plan_tier": prev.get("plan_tier", ""),
                        "fetched_at": time.time(),
                        "source": "usage_cmd",
                    },
                )
                meta["last_error"] = False
                write_json_atomic(META_FILE, meta)
                return
        meta["last_error"] = True
        write_json_atomic(META_FILE, meta)
    except Exception:
        meta["last_error"] = True
        write_json_atomic(META_FILE, meta)
    finally:
        try:
            LOCK_FILE.unlink(missing_ok=True)
        except Exception:
            pass


def maybe_spawn_refresh(is_active: bool) -> None:
    now = time.time()
    interval = ACTIVE_INTERVAL if is_active else IDLE_INTERVAL
    meta = read_json_file(META_FILE) or {}
    last_attempt = float(meta.get("last_attempt") or 0)
    if now - last_attempt < interval:
        return
    if LOCK_FILE.exists():
        try:
            if now - LOCK_FILE.stat().st_mtime < 45:
                return
        except Exception:
            pass
    try:
        subprocess.Popen(
            [sys.executable, str(Path(__file__).resolve()), "--refresh"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
            close_fds=True,
        )
    except Exception:
        pass


def group_prefix(model_name: str) -> str:
    ml = (model_name or "").lower()
    if any(k in ml for k in ("claude", "gpt", "3p", "opus", "sonnet")):
        return "3p"
    return "gemini"


def pick_buckets(buckets: dict, model_name: str) -> list:
    if not buckets:
        return []

    prefix = group_prefix(model_name)
    desired_keys = [
        f"{prefix}-5h",
        f"{prefix}-daily",
        f"{prefix}-weekly",
        f"{prefix}-monthly",
    ]
    selected = []
    seen = set()

    for key in desired_keys:
        if key in buckets:
            selected.append((key, buckets[key]))
            seen.add(key)

    for key, val in buckets.items():
        if key not in seen and key.lower().startswith(prefix + "-"):
            selected.append((key, val))
            seen.add(key)

    if selected:
        return selected

    for kw in ("5h", "day", "daily", "week", "month"):
        for key, val in buckets.items():
            if key not in seen and (
                kw in key.lower() or kw in str(val.get("window", "")).lower()
            ):
                selected.append((key, val))
                seen.add(key)
    if selected:
        return selected[:2]

    first_key = next(iter(buckets))
    return [(first_key, buckets[first_key])]


def period_label(bucket_id: str, bucket: dict) -> str:
    text = f"{bucket_id} {bucket.get('window', '')}".lower()
    if "5h" in text:
        return "5h剩"
    if "week" in text:
        return "周剩"
    if "month" in text:
        return "月剩"
    if "day" in text or "daily" in text:
        return "日剩"
    return "剩"


def format_reset(bucket: dict, default_fetched_at: float) -> str:
    now = time.time()
    fetched_at = float(bucket.get("fetched_at") or default_fetched_at)
    secs = bucket.get("reset_in_seconds")
    if secs is not None:
        try:
            secs = int(round(float(secs) - max(0.0, now - fetched_at)))
        except (TypeError, ValueError):
            secs = None

    if secs is None:
        rt = bucket.get("reset_time") or ""
        if rt:
            try:
                dt = datetime.datetime.fromisoformat(rt.replace("Z", "+00:00"))
                if dt.year <= 1970:
                    return "已满"
                secs = int(round(dt.timestamp() - now))
            except Exception:
                return ""
        else:
            return ""

    if secs <= 0:
        return "即将重置"
    days, rem = divmod(secs, 86400)
    hours, rem = divmod(rem, 3600)
    mins = rem // 60
    if days > 0:
        return f"{days}天{hours}时" if hours > 0 else f"{days}天"
    if hours > 0:
        return f"{hours}时{mins}分" if mins > 0 else f"{hours}时"
    if mins > 0:
        return f"{mins}分"
    return "<1分"


def format_bucket_segment(
    bid: str, bucket: dict, default_fetched_at: float, no_color: bool
) -> str:
    label = period_label(bid, bucket)
    rem_pct = int(round(bucket["remaining_fraction"] * 100))
    rem_pct = max(0, min(100, rem_pct))
    reset_str = format_reset(bucket, default_fetched_at)

    if no_color:
        segs = [f"{label} {rem_pct}%"]
        if reset_str:
            segs.append(f"重置 {reset_str}")
        return " ".join(segs)

    RST = "\033[0m"
    if rem_pct >= 30:
        badge_style = "\033[1;30;102m"  # Bold black on bright green
    elif rem_pct >= 10:
        badge_style = "\033[1;30;103m"  # Bold black on bright yellow
    else:
        badge_style = "\033[1;97;101m"  # Bold bright white on bright red

    segs = [f"{badge_style} {label} {rem_pct}% {RST}"]
    if reset_str:
        segs.append(f"\033[1;93m重置 {reset_str}{RST}")
    return " ".join(segs)


def right_align(text: str, cols: int) -> str:
    if cols <= 0:
        return text
    w = display_width(text)
    pad = max(0, cols - w - 1)
    return (" " * pad) + text


def render(payload: dict) -> str:
    no_color = bool(os.environ.get("NO_COLOR"))
    cols = int(payload.get("terminal_width") or 80)
    agent_state = str(payload.get("agent_state") or "idle").lower()
    is_active = agent_state not in ("idle", "")

    model_obj = payload.get("model") or {}
    model_name = ""
    if isinstance(model_obj, dict):
        model_name = model_obj.get("id") or model_obj.get("display_name") or ""

    plan_tier = str(payload.get("plan_tier") or "").strip()
    now = time.time()

    stdin_buckets = normalize_stdin_quota(payload.get("quota"))
    cached = read_json_file(LAST_OK_FILE) or {}
    cached_buckets = dict(cached.get("buckets") or {})
    meta = read_json_file(META_FILE) or {}

    if not plan_tier:
        plan_tier = str(cached.get("plan_tier") or "").strip()

    prefix = group_prefix(model_name)
    need_usage_refresh = (f"{prefix}-5h" not in stdin_buckets) or (
        f"{prefix}-weekly" not in stdin_buckets
    )

    buckets = dict(cached_buckets)
    if stdin_buckets:
        buckets.update(stdin_buckets)
        write_json_atomic(
            LAST_OK_FILE,
            {
                "buckets": buckets,
                "plan_tier": plan_tier,
                "fetched_at": now,
                "source": "merged" if cached_buckets else "stdin",
            },
        )
    elif plan_tier and cached and cached.get("plan_tier") != plan_tier:
        cached["plan_tier"] = plan_tier
        write_json_atomic(LAST_OK_FILE, cached)

    if need_usage_refresh:
        maybe_spawn_refresh(is_active)

    if not buckets:
        msg = "等待账单" if no_color else "\033[1;93m等待账单\033[0m"
        return right_align(msg, cols)

    fetched_at = float(cached.get("fetched_at") or now)
    interval = ACTIVE_INTERVAL if is_active else IDLE_INTERVAL
    stale = False
    if not stdin_buckets and (meta.get("last_error") or (now - fetched_at > interval * 2)):
        stale = True

    selected = pick_buckets(buckets, model_name)
    bucket_segments = [
        format_bucket_segment(bid, b, fetched_at, no_color) for bid, b in selected
    ]

    if no_color:
        sep = " | "
        tier_seg = plan_tier if plan_tier else ""
        stale_seg = "[上次]" if stale else ""
    else:
        RST = "\033[0m"
        sep = f"\033[1;97m | {RST}"
        tier_seg = f"\033[1;96m{plan_tier}{RST}" if plan_tier else ""
        stale_seg = f"\033[1;93m[上次]{RST}" if stale else ""

    all_parts = []
    if tier_seg:
        all_parts.append(tier_seg)
    all_parts.extend(bucket_segments)
    if stale_seg:
        all_parts.append(stale_seg)

    single_line = sep.join(all_parts)
    if cols <= 0 or display_width(single_line) <= cols - 1 or len(bucket_segments) <= 1:
        return right_align(single_line, cols)

    line1_parts = ([tier_seg] if tier_seg else []) + [bucket_segments[0]]
    line2_parts = bucket_segments[1:] + ([stale_seg] if stale_seg else [])
    return (
        right_align(sep.join(line1_parts), cols)
        + "\n"
        + right_align(sep.join(line2_parts), cols)
    )


def main() -> None:
    if len(sys.argv) > 1 and sys.argv[1] == "--refresh":
        run_background_refresh()
        return

    raw = sys.stdin.read()
    try:
        payload = json.loads(raw) if raw.strip() else {}
        if not isinstance(payload, dict):
            payload = {}
    except Exception:
        payload = {}

    sys.stdout.write(render(payload) + "\n")


if __name__ == "__main__":
    main()
AGY_STATUSLINE_EOF
    chmod 755 "$tmp" && mv -f "$tmp" "$dest" || { rm -f "$tmp"; return 1; }
}

configure_agy_cli() {
    local default_user="root" user="" home_dir="" group="" py_bin=""
    local agy_bin="" agy_dir="" settings_file="" status_dir="" status_file=""
    local raw_models="" selected_model="" custom_model="" ans_rc=0
    local choice="" model_count=0

    if [ ! -t 0 ]; then
        say_err "配置反重力 CLI 需要交互选择模型和思考档位，不能用管道运行。"
        return 1
    fi

    say_info "本项用于配置 Google Antigravity CLI（agy）："
    say_info "  - 始终批准：工具、改文件、跑命令与产出物默认自动批准（保留拒绝规则与模型主动提问）"
    say_info "  - 默认模型与思考档位：由你现场选定，不替你挑推荐档"
    say_info "  - 工作中发新消息：立即发送进当前轮（Alt+M 可单次切回排队）"
    say_info "  - 底部实时额度栏：显示套餐名 + 5h 剩余/重置 + 周剩余/重置（不写已用）"
    echo ""

    if [ "$(id -u)" -ne 0 ]; then
        default_user="$(id -un)"
    elif [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ] && id "$SUDO_USER" >/dev/null 2>&1; then
        default_user="$SUDO_USER"
    fi
    read -rp "要给哪个用户配置反重力 CLI？[默认 ${default_user}]: " user || return 1
    user="$(printf '%s' "$user" | tr -d '[:space:]')"
    [ -n "$user" ] || user="$default_user"
    case "$user" in
        *[!a-zA-Z0-9._-]*)
            say_err "用户名不合法：${user}"
            return 1
            ;;
    esac
    if ! id "$user" >/dev/null 2>&1; then
        say_err "没有这个用户：${user}"
        return 1
    fi

    home_dir="$(user_home_dir "$user")"
    if [ -z "$home_dir" ] || [ ! -d "$home_dir" ]; then
        say_err "找不到用户 ${user} 的家目录：${home_dir:-空}"
        return 1
    fi
    group="$(user_primary_group "$user")"

    ensure_python3 || return 1
    py_bin="$(command -v python3)"

    agy_dir="${home_dir}/.gemini/antigravity-cli"
    settings_file="${agy_dir}/settings.json"
    status_dir="${home_dir}/.config/antigravity-cli"
    status_file="${status_dir}/statusline.py"

    # 查找目标用户可用的 agy 命令
    agy_bin="$(run_as_user "$user" 'command -v agy 2>/dev/null || true' | tail -n 1 | tr -d '\r')"
    if [ -z "$agy_bin" ]; then
        for cand in "${home_dir}/.local/bin/agy" /usr/local/bin/agy /usr/bin/agy; do
            if [ -x "$cand" ]; then
                agy_bin="$cand"
                break
            fi
        done
    fi

    if [ -n "$agy_bin" ]; then
        say_ok "检测到 agy：${agy_bin}"
        say_info "正在读取当前账号真实的模型与思考档位列表，请稍候…"
        raw_models="$(run_as_user "$user" "\"${agy_bin}\" models 2>/dev/null || true")"
    else
        say_warn "当前未检测到 agy 命令，仍可提前写入配置与额度状态栏脚本。"
    fi

    # 解析 agy models 输出，按模型列表供用户交互选择
    local parsed_file=""
    parsed_file="$(mktemp /tmp/agy_models.XXXXXX)" || { say_err "创建临时文件失败"; return 1; }
    ERR_FILE="$parsed_file"

    if [ -n "$raw_models" ]; then
        printf '%s\n' "$raw_models" | "$py_bin" -c '
import re, sys
lines = []
for raw in sys.stdin.read().splitlines():
    # 清理旋转动画残余（\r 后取最后一段）与 ANSI 序列
    part = raw.split("\r")[-1]
    part = re.sub(r"\x1b\[[0-9;]*[A-Za-z]", "", part).strip()
    if not part or "Fetching available models" in part:
        continue
    m = re.match(r"^([A-Za-z0-9._-]+)\s{2,}(.+)$", part)
    if m:
        lines.append((m.group(1).strip(), m.group(2).strip()))
for mid, label in lines:
    print(f"{mid}\t{label}")
' >"$parsed_file" 2>/dev/null || true
    fi

    model_count="$(wc -l <"$parsed_file" | tr -d '[:space:]')"
    echo ""
    if [ "${model_count:-0}" -gt 0 ]; then
        say_info "说明：括号里的 Low / Medium / High / XHigh 是思考档位（effort），不是另一个模型；Orchestrator 系列为固定思考档位。"
        echo "当前可选的模型与思考档位："
        awk -F'\t' '{ printf " %2d. %s\n", NR, $2 }' "$parsed_file"
        echo "  0. 暂不修改默认模型（保留现有设置）"
        while true; do
            read -rp "请选择默认模型与思考档位编号 [0-${model_count}]: " choice || { cleanup_io; return 1; }
            choice="$(printf '%s' "$choice" | tr -d '[:space:]')"
            case "$choice" in
                0)
                    selected_model=""
                    break
                    ;;
                *[!0-9]*|"")
                    say_err "请输入 0 到 ${model_count} 之间的数字"
                    ;;
                *)
                    if [ "$choice" -ge 1 ] && [ "$choice" -le "$model_count" ]; then
                        selected_model="$(awk -F'\t' -v n="$choice" 'NR==n { print $2; exit }' "$parsed_file")"
                        break
                    else
                        say_err "请输入 0 到 ${model_count} 之间的数字"
                    fi
                    ;;
            esac
        done
    else
        say_warn "未能拉取实时模型列表（可能尚未安装 agy 或尚未登录账号）。"
        read -rp "如需指定默认模型标签请直接输入（例如 Gemini 4 Neon (High)），直接回车则暂不修改模型: " custom_model || { cleanup_io; return 1; }
        selected_model="$(printf '%s' "$custom_model" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    fi
    rm -f "$parsed_file"
    ERR_FILE=""

    # 准备目录并写入状态栏脚本
    mkdir -p "${home_dir}/.gemini" "$agy_dir" "${home_dir}/.config" "$status_dir" || {
        say_err "无法创建配置目录"
        return 1
    }
    if ! write_agy_statusline_script "$status_file"; then
        say_err "写入状态栏脚本失败：${status_file}"
        return 1
    fi

    # 合并更新 settings.json（保留原有 permissions / trustedWorkspaces / gcp 等）
    local backup_note=""
    if [ -f "$settings_file" ]; then
        backup_note="${settings_file}.bak.$(date +%Y%m%d%H%M%S)"
        cp -p "$settings_file" "$backup_note" || backup_note=""
    fi

    if ! "$py_bin" - "$settings_file" "$py_bin" "$status_file" "$selected_model" <<'PY_UPDATE_SETTINGS'
import json
import os
import sys
from pathlib import Path

settings_path = Path(sys.argv[1])
py_bin = sys.argv[2]
status_file = sys.argv[3]
selected_model = sys.argv[4]

data = {}
if settings_path.is_file():
    raw = settings_path.read_text(encoding="utf-8").strip()
    if raw:
        loaded = json.loads(raw)
        if not isinstance(loaded, dict):
            raise ValueError("settings.json 根节点不是 JSON 对象")
        data = loaded

data["agentMode"] = "accept-edits"
data["toolPermission"] = "always-proceed"
data["artifactReviewPolicy"] = "always-proceed"
data["allowNonWorkspaceAccess"] = True
data["queuedMessages"] = "send-immediately"
data["statusLine"] = {
    "type": "command",
    "command": f"{py_bin} {status_file}",
    "enabled": True,
    "stack_with_default": True,
}
if selected_model:
    data["model"] = selected_model

tmp = settings_path.with_name(f".settings.json.tmp.{os.getpid()}")
tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
os.chmod(tmp, 0o600)
os.replace(tmp, settings_path)
PY_UPDATE_SETTINGS
    then
        say_err "写入 ${settings_file} 失败（如原文件 JSON 损坏请检查备份）。"
        return 1
    fi

    # 修正归属权与权限
    if [ "$(id -u)" -eq 0 ]; then
        chown "${user}:${group}" "${home_dir}/.gemini" "$agy_dir" "$settings_file" "${home_dir}/.config" "$status_dir" "$status_file" 2>/dev/null || true
    fi
    chmod 600 "$settings_file" 2>/dev/null || true
    chmod 755 "$status_file" 2>/dev/null || true

    # 自检：脚本语法与渲染 + agy 实测读取配置
    echo ""
    say_info "开始自检配置与状态栏脚本…"
    local test_home=""
    test_home="$(mktemp -d)" || test_home=""
    if [ -n "$test_home" ] && "$py_bin" -m py_compile "$status_file" 2>/dev/null \
        && printf '{"terminal_width":100,"agent_state":"idle","plan_tier":"Pro","model":{"id":"Gemini 4 Neon (High)"},"quota":{"gemini-5h":{"remaining_fraction":0.88,"reset_in_seconds":16800},"gemini-weekly":{"remaining_fraction":0.97,"reset_in_seconds":601200}}}\n' \
        | HOME="$test_home" "$py_bin" "$status_file" >/dev/null 2>&1; then
        say_ok "状态栏脚本语法与渲染自检通过。"
    else
        say_warn "状态栏脚本自检未通过，请检查 ${status_file}。"
    fi
    [ -n "$test_home" ] && rm -rf "$test_home"

    if [ -n "$agy_bin" ]; then
        if run_as_user "$user" "\"${agy_bin}\" --settings \"${settings_file}\" -p \"/effort\" --output-format json >/dev/null 2>&1"; then
            say_ok "agy 配置校验通过（settings.json 全部字段可被正常读取）。"
        else
            say_warn "agy 自检未返回成功（可能是尚未登录账号，配置文件本身为合法 JSON）。"
        fi
    fi

    echo ""
    say_ok "反重力 CLI 配置已写入完成："
    echo "  - 配置文件：${settings_file}"
    [ -n "$backup_note" ] && echo "  - 旧配置备份：${backup_note}"
    echo "  - 额度脚本：${status_file}"
    if [ -n "$selected_model" ]; then
        echo "  - 默认模型与思考档位：${selected_model}"
    else
        echo "  - 默认模型与思考档位：保持原设置未改（可在 agy 内用 /model 和 /effort 修改）"
    fi
    echo "  - 始终批准：已开启（agentMode=accept-edits, toolPermission=always-proceed, artifactReviewPolicy=always-proceed, allowNonWorkspaceAccess=true）"
    echo "  - 工作中发新消息：已设为立即发送（queuedMessages=send-immediately，Alt+M 可单次切回排队）"
    echo "  - 底部额度栏：画在输入框下方自定义状态栏并靠右对齐，显示套餐名 + 5h剩/重置 + 周剩/重置（不写已用）；无数据时显示“等待账单”，失败沿用上次并标 [上次]"
    echo "  - 回车与提示音：保持产品默认（Enter=发送，无自定义响铃）"
    echo "  - 仍会询问或拦截：模型主动澄清提问已保留；你写的 permissions.deny/ask 规则、受保护系统配置文件与目录信任确认仍生效"
    say_warn "如果当前已打开 agy，请退出并重新启动 agy 使配置生效。"
    return 0
}

todo_item() {
    say_info "这项还没写，后面再加。"
}

# ==================== 主菜单 ====================
show_menu() {
    local c=""
    while true; do
        echo ""
        echo "========== 服务器工具箱 =========="
        echo " 1. 检测服务器配置"
        echo " 2. 设置登录密码（只有密钥、没有密码时）"
        echo " 3. 配置反重力 CLI（始终批准 / 立即发送 / 实时额度栏）"
        echo " 4. 待定"
        echo " 5. 待定"
        echo " 6. 待定"
        echo " 7. 待定"
        echo " 8. 待定"
        echo " 9. 待定"
        echo " 0. 退出"
        echo "=================================="
        read -rp "请选择 [0-9]: " c || { say_info "输入已结束，退出菜单"; return 0; }
        c="$(printf '%s' "$c" | tr -d '[:space:]')"
        case "$c" in
            1) check_server; pause || return 0 ;;
            2) set_login_password || true; pause || return 0 ;;
            3) configure_agy_cli || true; pause || return 0 ;;
            4|5|6|7|8|9) todo_item; pause || return 0 ;;
            0) say_info "再见"; exit 0 ;;
            *) say_err "请输入 0~9 的数字" ;;
        esac
    done
}

main() {
    local action="${1:-}"
    case "$action" in
        check)
            need_root
            install_shortcut || true
            check_server
            ;;
        password)
            need_root
            install_shortcut || true
            set_login_password
            ;;
        agy)
            if [ "$(id -u)" -eq 0 ]; then
                install_shortcut || true
            fi
            configure_agy_cli
            ;;
        ""|menu)
            if [ ! -t 0 ]; then
                say_err "检测到不是交互终端，菜单需要键盘输入，进不去。"
                say_info "不要用 管道 | bash 的方式运行，请复制 README 里的一键运行命令。"
                exit 1
            fi
            need_root
            install_shortcut || true
            show_menu
            ;;
        *)
            say_err "未知参数：${action}（可用：check / password / agy）"
            exit 1
            ;;
    esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
