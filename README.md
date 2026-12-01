# 服务器工具箱

在 Linux 服务器上打开一个中文菜单。第 1 项体检这台机器，第 2 项给只有密钥、没有密码的账号设一个登录密码，第 3 项配置反重力 CLI（Google Antigravity CLI）。第 4 到第 9 项先留着，以后再加。

第 2 项只设置系统账号的密码，用来进服务商网页控制台，或在本机 su、sudo。SSH 配置保持原样，原来用密钥登录就还用密钥。

第 3 项配置 `~/.gemini/antigravity-cli/settings.json` 并安装底部实时额度状态栏脚本（`~/.config/antigravity-cli/statusline.py`）：开启始终批准（保留拒绝规则与模型主动提问）、交互选择默认模型与思考档位、工作中发新消息立即发送、底部靠右实时显示套餐名 + 5 小时剩余/重置 + 周剩余/重置（不写已用），并保持回车发送与产品默认提示音。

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
fuwuqi update
```

## 菜单

1. 检测服务器配置：系统、CPU、内存、硬盘、公网 IP、地区、下载和上传
2. 设置登录密码（只有密钥、没有密码时）
3. 配置反重力 CLI（始终批准 / 选模型与思考档 / 工作中立即发送 / 5h+周实时额度栏）
4. 待定
5. 待定
6. 待定
7. 待定
8. 待定
9. 待定

体检会往临时目录写大约 128MB，并向 Cloudflare 下载约 50MB、上传约 20MB。
