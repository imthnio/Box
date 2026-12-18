# 服务器工具箱

## 一键运行

用 root。复制这一行。缺 bash 或 curl 时会先装上。

```sh
sh -c 'set -e; if [ "$(id -u)" -eq 0 ]; then run=""; elif command -v sudo >/dev/null 2>&1; then run="sudo"; else echo "请用 root 运行，或先安装 sudo" >&2; exit 1; fi; if ! command -v bash >/dev/null 2>&1 || ! command -v curl >/dev/null 2>&1; then if command -v apk >/dev/null 2>&1; then $run apk add --no-cache bash curl ca-certificates || { v=$(sed -n "s|.*/alpine/\([^/]*\)/main.*|\1|p" /etc/apk/repositories 2>/dev/null | head -n 1); [ -n "$v" ] || { [ -f /etc/alpine-release ] && v="v$(cut -d. -f1,2 /etc/alpine-release)" || v=latest-stable; }; for m in http://dl-cdn.alpinelinux.org/alpine http://mirrors.aliyun.com/alpine http://mirrors.tuna.tsinghua.edu.cn/alpine http://mirror.leaseweb.com/alpine http://mirrors.edge.kernel.org/alpine; do $run apk add --no-cache --repositories-file /dev/null -X "$m/$v/main" -X "$m/$v/community" bash curl ca-certificates && break; done || true; }; elif command -v apt-get >/dev/null 2>&1; then { $run env DEBIAN_FRONTEND=noninteractive apt-get update -qq && $run env DEBIAN_FRONTEND=noninteractive apt-get install -y bash curl ca-certificates; } || true; elif command -v dnf >/dev/null 2>&1; then $run dnf install -y bash curl ca-certificates || true; elif command -v yum >/dev/null 2>&1; then $run yum install -y bash curl ca-certificates || true; elif command -v pacman >/dev/null 2>&1; then $run pacman -Sy --noconfirm bash curl ca-certificates || true; elif command -v zypper >/dev/null 2>&1; then $run zypper --non-interactive install bash curl ca-certificates || true; elif command -v opkg >/dev/null 2>&1; then { $run opkg update && $run opkg install bash curl ca-certificates; } || true; fi; fi; command -v bash >/dev/null 2>&1 || { echo "装不上 bash，请手动安装后再运行" >&2; exit 1; }; command -v curl >/dev/null 2>&1 || command -v wget >/dev/null 2>&1 || { echo "装不上 curl / wget，请手动安装后再运行" >&2; exit 1; }; f=$(mktemp) || exit 1; trap '"'"'rm -f "$f"'"'"' EXIT; trap '"'"'rm -f "$f"; exit 130'"'"' INT; trap '"'"'rm -f "$f"; exit 143'"'"' TERM; dl() { if command -v curl >/dev/null 2>&1; then curl -fsSL --connect-timeout 10 --max-time 60 -o "$1" "$2"; else wget -q -T 30 -O "$1" "$2"; fi; }; ok=""; for u in https://raw.githubusercontent.com/imthnio/Box/main/install.sh https://cdn.jsdelivr.net/gh/imthnio/Box@main/install.sh; do if dl "$f" "$u" && [ -s "$f" ] && head -n 1 "$f" | grep -q "^#!/bin/bash" && grep -q "toolbox-onekey-begin" "$f"; then ok=1; break; fi; : > "$f"; done; [ -n "$ok" ] || { echo "下载失败：两个源都连不上，请检查网络后重试" >&2; exit 1; }; if [ -n "$run" ]; then sudo bash "$f"; else bash "$f"; fi'
```

## dp无限N（菜单 13）

「dp无限N」把 [Minglink/dsh-infinite-gen-n](https://github.com/Minglink/dsh-infinite-gen-n)（无限N代，DeepSeek Harness 破甲插件）装进本机的 DeepSeek Harness，并自动跟随上游更新到最新版。

在工具箱菜单输入 `13` 进入，也可以直接命令行：

```sh
fuwuqi dp                        # 打开 dp无限N 管理菜单（安装 / 更新 / 检查 / 状态 / 回滚 / 卸载）
fuwuqi dp --update               # 检查上游，有更新就更新到最新版；未安装则安装
fuwuqi dp --force                # 强制重装上游最新版（同版本也覆盖）
fuwuqi dp --check                # 只检查更新，不安装
fuwuqi dp --status               # 查看安装状态与上游最新版本
fuwuqi dp --backups              # 查看可回滚的备份点
fuwuqi dp --rollback <时间戳>     # 回滚到指定备份点（回滚后暂停自动更新）
fuwuqi dp --uninstall            # 卸载（保留聊天记录与备份）
fuwuqi dp --status -p desktop    # 指定 DSH profile（默认自动探测已装插件的 profile）
fuwuqi dp --status --home /path  # 指定 DSH_HOME（默认 ~/.dsh 或环境变量 DSH_HOME）
```

- **自动更新**：每次打开工具箱菜单都会静默检查上游 `main` 的最新版本号与提交；发现新版本或同版本新提交时，自动调用上游官方安装器强制覆盖到最新版，并记录状态到 `$DSH_HOME/dp-infinite-n/state`。手动回滚后自动更新暂停，重新选择「安装 / 更新到最新版」即可恢复跟随。
- **安装位置**：写入 `$DSH_HOME/plugins/dsh-infinite-gen-n` 并登记到所选 profile 的依赖与 `dsh.profile.bundles`；更新前自动备份到 `$DSH_HOME/plugin-backups`，可回滚。
- **全新机器**：本机没有 DeepSeek Harness 时，会尝试用 npm 自动安装 `@deepseek-ai/dsh@latest`（需要 Node.js >= 20 与 npm）并初始化 profile；已安装 DSH 的机器直接复用现有环境。
- **环境变量**：`DSH_HOME` 指定 DeepSeek Harness 目录；`DP_INFINITE_NO_AUTO_UPDATE=1` 可跳过本次打开菜单时的自动更新。

## 清理DSH聊天记录（菜单 14）

「清理DSH聊天记录」用于清理本机 DeepSeek Harness（DSH）的工作区项目、聊天会话与留在本机的记忆，让 DSH 恢复到未聊过天的初始状态；同时严格保留已填写的 API 凭证与所有权限（如控制电脑权限、系统 TCC 权限、插件与桌面端设置）。

在工具箱菜单输入 `14` 进入，也可以直接命令行：

```sh
fuwuqi dsh-clean                        # 交互式预览并确认后清理
fuwuqi dsh-clean --dry-run              # 仅扫描预览将要清理和保留的内容，不实际删除
fuwuqi dsh-clean --yes                  # 跳过交互确认直接执行清理
fuwuqi dsh-clean --keep-workspace-files # 仅清空聊天/记忆与工作区列表，保留默认工作区里的项目文件
fuwuqi dsh-clean --user <用户名>         # 指定目标用户（默认当前用户或 SUDO_USER）
fuwuqi dsh-clean --home /path/to/.dsh   # 指定 DSH_HOME（默认 ~/.dsh 或环境变量 DSH_HOME）
```

- **清理范围**：`~/.dsh/sessions`、`~/.dsh/storages/session_projcache`、`session_auto_resume*`、`~/.dsh/attachments`、本机记忆目录（`memories` / `memory` / `memory_stores` / `MEMORY.md`）、`workspace.json` 及默认工作区 `~/Documents/deepseek-harness/` 内的项目文件（外部工作区目录仅移出 DSH 列表、不删除原磁盘文件），以及桌面端前端会话缓存（`Local Storage` / `Session Storage` / `blob_storage`）。
- **严格保留**：`~/.dsh/.credentials.yaml`（API 密钥与凭证）、`~/.dsh/storages/cua_permissions*`（控制电脑权限）、`Computer Use` 助手与系统权限、`profiles` / `plugins`（含 dp无限N）/ `skills` / `AGENTS.md`，以及桌面端 `settings.json` / `Cookies`。
