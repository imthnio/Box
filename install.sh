#!/bin/bash
# toolbox-onekey-begin
#======================================================================
# 服务器工具箱
#----------------------------------------------------------------------
# 在 Linux 服务器上打开一个中文菜单：
#   1. 检测这台机器的配置、硬盘和网速
#   2. 只有密钥、没有密码时，给系统账号设一个登录密码
#   3–9. 还没写，先占着位置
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
        echo " 3. 待定"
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
            3|4|5|6|7|8|9) todo_item; pause || return 0 ;;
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
            say_err "未知参数：${action}（可用：check / password）"
            exit 1
            ;;
    esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
