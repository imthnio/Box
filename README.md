# 服务器工具箱

在 Linux 服务器上打开一个中文菜单。第 1 项体检这台机器，第 2 项给只有密钥、没有密码的账号设一个登录密码，第 3 项配置反重力 CLI（Google Antigravity CLI），第 4 项扫描并选择清理本机各类 AI CLI 聊天记录，第 5 项扫描并选择清理本机垃圾缓存、卸载残留与无用代码仓库备份，第 6 项开启/禁止本机 IPv6 出口或设置 IPv4 优先。第 7 到第 9 项先留着，以后再加。

第 2 项只设置系统账号的密码，用来进服务商网页控制台，或在本机 su、sudo。SSH 配置保持原样，原来用密钥登录就还用密钥。

第 3 项配置 `~/.gemini/antigravity-cli/settings.json` 并安装底部实时额度状态栏脚本（`~/.config/antigravity-cli/statusline.py`）：开启始终批准（保留拒绝规则与模型主动提问）、交互选择默认模型与思考档位、工作中发新消息立即发送、底部靠右实时显示套餐名 + 5 小时剩余/重置 + 周剩余/重置（不写已用），并保持回车发送与产品默认提示音。

第 4 项自动扫描本机各类 AI CLI 的聊天/会话记录（支持 Claude Code、反重力 CLI / agy、Grok、Codex、Gemini CLI、Qwen Code、OpenCode、Cursor CLI、Aider、Kimi、Copilot、Goose、Amp、Droid、Cline、Continue、Pi、OpenClaw 等，并自动发现其他未列出的 CLI 会话目录），支持查看明细、按编号多选或全选清理，同时自动保留登录凭据、API Key、配置文件与插件。

第 5 项分类扫描本机垃圾并按风险分级标注（`[安全]` / `[留意]` / `[确认]`）：包括系统与包管理器缓存（APT/DNF/YUM/Pacman/Zypper/APK、systemd 日志、旧轮转日志、崩溃转储、过期临时文件）、卸载残留（DPKG `rc` 残留配置、APT/Pacman 无用依赖、Snap 旧版本、失效软链接、`*.bak`/`*.old` 配置备份残留）、开发者缓存（pip/uv/npm/yarn/pnpm/bun/Go/Cargo/Gradle/`__pycache__`/Docker 等）以及无用代码仓库备份（命名的备份副本、同源重复克隆仓库、归档备份文件、长期未动构建产物）。支持 `s` 一键只选安全项、`d <编号>` 查看明细后再确认清理。

第 6 项管理本机 IPv6 出口：先实时检测网卡 IPv6 地址、默认路由、内核开关、防火墙拦截状态、`/etc/gai.conf` 优先级及 IPv6/IPv4 实际连通性；禁止 IPv6 出口默认通过独立的 `nftables` 表 / `ip6tables` 链主动拒绝新出站 IPv6（不干扰 UFW/Firewalld/Docker，不踢现有 IPv6 SSH，保留 `::1` 与网卡 NDP，程序毫秒级回退 IPv4，并支持 systemd/OpenRC 重启持久化）；也支持一键开启恢复、仅设 IPv4 优先或通过 `sysctl` 彻底禁用非回环 IPv6。

## 一键运行

用 root。复制这一行。缺 bash 或 curl 时会先装上。

```sh
sh -c 'set -e; if [ "$(id -u)" -eq 0 ]; then run=""; elif command -v sudo >/dev/null 2>&1; then run="sudo"; else echo "请用 root 运行，或先安装 sudo" >&2; exit 1; fi; if ! command -v bash >/dev/null 2>&1 || ! command -v curl >/dev/null 2>&1; then if command -v apk >/dev/null 2>&1; then $run apk add --no-cache bash curl ca-certificates; elif command -v apt-get >/dev/null 2>&1; then $run env DEBIAN_FRONTEND=noninteractive apt-get update -qq; $run env DEBIAN_FRONTEND=noninteractive apt-get install -y bash curl ca-certificates; elif command -v dnf >/dev/null 2>&1; then $run dnf install -y bash curl ca-certificates; elif command -v yum >/dev/null 2>&1; then $run yum install -y bash curl ca-certificates; elif command -v pacman >/dev/null 2>&1; then $run pacman -Sy --noconfirm bash curl ca-certificates; elif command -v zypper >/dev/null 2>&1; then $run zypper --non-interactive install bash curl ca-certificates; elif command -v opkg >/dev/null 2>&1; then $run opkg update; $run opkg install bash curl ca-certificates; else echo "装不上 bash / curl，请手动安装后再运行" >&2; exit 1; fi; fi; command -v bash >/dev/null 2>&1 && command -v curl >/dev/null 2>&1 || { echo "装不上 bash / curl，请手动安装后再运行" >&2; exit 1; }; f=$(mktemp) || exit 1; trap '"'"'rm -f "$f"'"'"' EXIT; trap '"'"'rm -f "$f"; exit 130'"'"' INT; trap '"'"'rm -f "$f"; exit 143'"'"' TERM; ok=""; for u in https://raw.githubusercontent.com/imthnio/Box/main/install.sh https://cdn.jsdelivr.net/gh/imthnio/Box@main/install.sh; do if curl -fsSL --connect-timeout 10 --max-time 60 -o "$f" "$u" && [ -s "$f" ] && head -n 1 "$f" | grep -q "^#!/bin/bash" && grep -q "toolbox-onekey-begin" "$f"; then ok=1; break; fi; : > "$f"; done; [ -n "$ok" ] || { echo "下载失败：两个源都连不上，请检查网络后重试" >&2; exit 1; }; if [ -n "$run" ]; then sudo bash "$f"; else bash "$f"; fi'
```

不要用 `curl | bash`，那种方式进不了菜单。

装好以后，在终端输入 `fuwuqi` 打开菜单。

**再次运行即自动更新**：
- 再次运行上方一键命令，或直接运行已安装的 `fuwuqi`（/ `fuwuqi update`），会自动从 GitHub 检查并更新到最新版本。
- 电脑/服务器上已经配置过第 3 项（反重力 CLI）时，再次运行 `fuwuqi agy` 或菜单第 3 项会自动进入**更新模式**：直接回车保持当前模型，平滑升级 `statusline.py` 与 `settings.json`（保留现有拒绝规则与信任目录）。

只跑某一项：

```sh
fuwuqi check
fuwuqi password
fuwuqi agy
fuwuqi chat          # 清理本机 CLI 聊天记录（加 --scan 仅扫描不清理）
fuwuqi clean         # 清理本机垃圾（加 --scan 仅扫描不清理）
fuwuqi ipv6          # 管理本机 IPv6 出口（支持 status / on / off / v4first）
fuwuqi update
```

## 菜单

1. 检测服务器配置：系统、CPU、内存、硬盘、公网 IP、地区、下载和上传
2. 设置登录密码（只有密钥、没有密码时）
3. 配置反重力 CLI（始终批准 / 选模型与思考档 / 工作中立即发送 / 5h+周实时额度栏）
4. 清理本机 CLI 聊天记录（扫描 Claude / 反重力 / Grok / Codex 等，交互选择清理）
5. 清理本机垃圾（系统与开发缓存 / 卸载残留 / 无用代码仓库备份等，分级交互清理）
6. 管理本机 IPv6 出口（禁止 / 开启本机 IPv6 出站 / 设置 IPv4 优先）
7. 待定
8. 待定
9. 待定

体检会往临时目录写大约 128MB，并向 Cloudflare 下载约 50MB、上传约 20MB。
