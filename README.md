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

## ddy无限N（菜单 15）

「ddy无限N」把 [uernamezzj/WorkBuddy-Prompt-Patcher](https://github.com/uernamezzj/WorkBuddy-Prompt-Patcher)（WorkBuddy 桌面端提示词备份 / 破甲 / 校验工具）接进工具箱。**主菜单输入 `15` 选中后无须再选子菜单**：自动检查并更新上游补丁器 → 自动退出 WorkBuddy 释放文件锁 → 注入界面标识与六轨、R7 记忆兜底、R8 清单校验、R9 原生 Hooks → 校验覆盖矩阵 → macOS 自动 ad-hoc 重签名 → 自动重启 WorkBuddy。也可以直接命令行 `fuwuqi ddy`，默认就是同样的全自动流程。

```sh
fuwuqi ddy                        # 全自动：更新补丁器 → 注入校验 → 重启（默认）
fuwuqi ddy --dry-run              # 安全预演：不改 WorkBuddy 文件，不关闭/重启客户端
fuwuqi ddy --force                # 强制重装上游最新补丁器源码后，再全自动运行
fuwuqi ddy --update               # 仅安装 / 更新补丁器缓存，不修改 WorkBuddy
fuwuqi ddy --check                # 只检查上游是否有更新，不安装、不注入
fuwuqi ddy --status               # 查看界面标识、后台自动更新、补丁器版本与上次执行结果
fuwuqi ddy --verify               # 只读校验当前 WorkBuddy 是否覆盖全绿
fuwuqi ddy --restore              # 还原官方原版、移除界面标识并暂停后台自动更新 → 重启
fuwuqi ddy --logs                 # 查看最近一次运行日志尾部
fuwuqi ddy --uninstall            # 先恢复官方原版，再移除补丁器缓存（-y 可免确认）
fuwuqi ddy --menu                 # 交互管理菜单（安装/更新/预演/校验/恢复/卸载）
fuwuqi ddy --no-restart           # 本次注入或还原后不自动启动 WorkBuddy
fuwuqi ddy --no-watcher           # 本次成功部署后不安装后台自动更新守护
```

- **选中即全自动**：首次选择自动下载并托管上游最新 `main`；随后选择始终重新执行注入，因此 WorkBuddy 自动升级把模板重置后，只要再选一次 `15` 就能重新生效。每次都会比对上游 `PATCHER_VERSION` 与 `main` 提交 SHA，同版本的新提交也会自动更新；已有缓存遇网络故障时会继续离线运行。
- **WorkBuddy 里看得见**：部署成功后，WorkBuddy 窗口右上角会常驻一枚绿边深色胶囊徽标 **`● ddy无限N 已开启`**（`pointer-events:none`，不拦截点击）。它注入到上游已解包的 renderer runtime（不修改 `app.asar`），并与提示词补丁一起由 macOS 重签名封章。`fuwuqi ddy --status` 会显示“界面标识：已显示…”。执行 `--restore`、`--uninstall` 或部署失败时，会把 runtime 按字节还原为原始文件，徽标立即消失。
- **及时跟随上游**：macOS 成功部署后会安装当前用户的 LaunchAgent（`~/Library/LaunchAgents/com.fuwuqi.ddy-infinite-n.plist`，日志在状态目录 `watch.log`），**每 120 秒用 `git ls-remote` 比对上游 `main` 提交（不吃 GitHub API 限额）**。发现新版本或同版本新提交时：先把最新源码拉入缓存；若 WorkBuddy 没开着就立刻自动部署（不主动启动客户端），下次打开即生效；若 WorkBuddy 正开着，为避免打断对话只更新缓存并标记“待应用”，等关闭后的下一次巡检（最多约 2 分钟）自动部署。手动再选 `15` 可立即应用。`--restore` 会暂停并移除后台守护，重新选择 `15` 会恢复；`--no-watcher` / `DDY_INFINITE_NO_WATCHER=1` 可显式关闭后台守护。
- **打开菜单也会巡检**：`fuwuqi` 主菜单打开时自动执行一次上游检查；若发现更新且客户端未运行会直接更新部署，若客户端在运行会提示“有更新待应用：关闭 WorkBuddy 后会自动部署，或现在选择菜单 15 立即应用”。`--check`、`--status` 仍为只读检查，不安装、不注入。
- **自动处理客户端**：运行前 `WorkBuddy.app` 已开着会自动退出，结束后自动重启；如果原来没开也会在成功后自动启动，并提示“新建会话”生效。重启前会清除宿主可能导出的 `ELECTRON_RUN_AS_NODE` / `NODE_OPTIONS`，避免 Electron 被误当成 Node 解释器而瞬间退出。原来没开且执行失败时不会强行打开。`--dry-run`、`--check`、`--status`、`--verify`、`--logs` 不会关闭或重启客户端。
- **缓存与状态位置**：补丁器源码在 `~/.local/share/fuwuqi/ddy-infinite-n`；状态、JSON 校验报告、日志（`run.log` / `dry-run.log` / `restore.log` / `verify.log`）与旧版工具源码备份在 `~/.local/state/fuwuqi/ddy-infinite-n`。用 `sudo fuwuqi` 运行时会自动定位真实的桌面用户并切回该用户身份写入，避免误写 `/root`。
- **备份与还原**：WorkBuddy 官方原版的模板 / SOUL / 记忆 / Hooks 备份和完整还原由上游补丁器管理；`fuwuqi ddy --restore` 会自动关闭客户端、移除界面徽标、调用上游 `--restore`，并对 macOS 应用重签名后重启。还原后自动更新进入 `paused`，不会在后台把官方原版又改回去；重新选择 `15` 才会再次开启。`--uninstall` 也会先还原官方原版、移除 LaunchAgent 再删除本功能的缓存。
- **适用环境**：上游补丁器面向已安装并至少启动登录过一次的 WorkBuddy 桌面客户端（Windows / macOS）。在已安装 WorkBuddy 的 macOS 上，本工具箱会完成整套下载、运行、重签与重启流程；Linux 服务器没有桌面客户端时会直接提示，不会改动系统。Python 3.8+ 缺失时，Linux 包管理器或 Homebrew 可用的情况下会自动安装。
- **环境变量**：`DDY_INFINITE_REPO` / `DDY_INFINITE_REF` 覆盖上游仓库 / 分支；`DDY_INFINITE_HOME` / `DDY_INFINITE_STATE` 覆盖补丁器缓存 / 状态目录；`DDY_INFINITE_WATCH_INTERVAL=120` 调整后台巡检秒数（最低 30）；`DDY_INFINITE_NO_WATCHER=1` 不安装后台守护（仍会随菜单 / 选择检查）；`DDY_INFINITE_NO_RESTART=1` 注入或还原后不启动 WorkBuddy；`DDY_INFINITE_PYTHON` 指定 Python；`DDY_INFINITE_USER` 指定 WorkBuddy 所属用户。
- **回归测试**：`bash tests/test_ddy_infinite_n.sh` 使用假上游与假补丁器，在不联网、不触碰真实 WorkBuddy 的前提下覆盖首次安装、界面徽标注入/幂等/逐字节还原、自动更新、同版本新提交、后台巡检（未运行立即部署 / 运行中延后 / 菜单提示 / 暂停与禁用）、预演、失败回滚徽标、仅校验、恢复、强制重装、离线缓存与卸载等流程。
