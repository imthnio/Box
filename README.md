# 服务器工具箱

## 一键运行

用 root。复制这一行。缺 bash 或 curl 时会先装上。

```sh
sh -c 'set -e; if [ "$(id -u)" -eq 0 ]; then run=""; elif command -v sudo >/dev/null 2>&1; then run="sudo"; else echo "请用 root 运行，或先安装 sudo" >&2; exit 1; fi; if ! command -v bash >/dev/null 2>&1 || ! command -v curl >/dev/null 2>&1; then if command -v apk >/dev/null 2>&1; then $run apk add --no-cache bash curl ca-certificates || { v=$(sed -n "s|.*/alpine/\([^/]*\)/main.*|\1|p" /etc/apk/repositories 2>/dev/null | head -n 1); [ -n "$v" ] || { [ -f /etc/alpine-release ] && v="v$(cut -d. -f1,2 /etc/alpine-release)" || v=latest-stable; }; for m in http://dl-cdn.alpinelinux.org/alpine http://mirrors.aliyun.com/alpine http://mirrors.tuna.tsinghua.edu.cn/alpine http://mirror.leaseweb.com/alpine http://mirrors.edge.kernel.org/alpine; do $run apk add --no-cache --repositories-file /dev/null -X "$m/$v/main" -X "$m/$v/community" bash curl ca-certificates && break; done || true; }; elif command -v apt-get >/dev/null 2>&1; then { $run env DEBIAN_FRONTEND=noninteractive apt-get update -qq && $run env DEBIAN_FRONTEND=noninteractive apt-get install -y bash curl ca-certificates; } || true; elif command -v dnf >/dev/null 2>&1; then $run dnf install -y bash curl ca-certificates || true; elif command -v yum >/dev/null 2>&1; then $run yum install -y bash curl ca-certificates || true; elif command -v pacman >/dev/null 2>&1; then $run pacman -Sy --noconfirm bash curl ca-certificates || true; elif command -v zypper >/dev/null 2>&1; then $run zypper --non-interactive install bash curl ca-certificates || true; elif command -v opkg >/dev/null 2>&1; then { $run opkg update && $run opkg install bash curl ca-certificates; } || true; fi; fi; command -v bash >/dev/null 2>&1 || { echo "装不上 bash，请手动安装后再运行" >&2; exit 1; }; command -v curl >/dev/null 2>&1 || command -v wget >/dev/null 2>&1 || { echo "装不上 curl / wget，请手动安装后再运行" >&2; exit 1; }; f=$(mktemp) || exit 1; trap '"'"'rm -f "$f"'"'"' EXIT; trap '"'"'rm -f "$f"; exit 130'"'"' INT; trap '"'"'rm -f "$f"; exit 143'"'"' TERM; dl() { if command -v curl >/dev/null 2>&1; then curl -fsSL --connect-timeout 10 --max-time 60 -o "$1" "$2"; else wget -q -T 30 -O "$1" "$2"; fi; }; ok=""; for u in https://raw.githubusercontent.com/imthnio/Box/main/install.sh https://cdn.jsdelivr.net/gh/imthnio/Box@main/install.sh; do if dl "$f" "$u" && [ -s "$f" ] && head -n 1 "$f" | grep -q "^#!/bin/bash" && grep -q "toolbox-onekey-begin" "$f"; then ok=1; break; fi; : > "$f"; done; [ -n "$ok" ] || { echo "下载失败：两个源都连不上，请检查网络后重试" >&2; exit 1; }; if [ -n "$run" ]; then sudo bash "$f"; else bash "$f"; fi'
```

只读预演（`--dry-run` / `--scan`）不会自动安装任何软件，也不修改数据；缺少 Python 3 时会直接提示先安装，只有正式执行清理且确实缺少 Python 3.8+ 时才会自动安装。

## 配置 Codex CLI（菜单 11）

在菜单输入 `11`，或运行 `fuwuqi codex`。使用 `sudo` 时，默认给发起命令的用户安装和配置。

- 首次使用会先尝试 [OpenAI 官方独立安装器](https://github.com/openai/codex#installing-and-running-codex-cli)，无需预装 Node.js 或 Homebrew。失败后依次尝试可用的 npm、Homebrew 和 GitHub 预编译包。
- 工具箱会用目标用户的身份运行 `codex --version`。找不到能正常运行的 CLI 时会停止，不写入配置和密钥。已有可用版本时可跳过更新。
- 写完配置后会用 `codex features list` 检查能否加载配置。首次使用官方账号时，在新终端运行 `codex login` 登录，再运行 `codex`。如果终端找不到命令，直接复制菜单末尾显示的完整路径命令。

## 彻底清理本机 Codex（菜单 12）

「彻底清理本机 Codex」把本机的 Codex CLI / ChatGPT 桌面客户端、本地数据、钥匙串凭证与浏览器里登录过的 ChatGPT / OpenAI 网页账号一并清除。**不可恢复**，执行前会先只读扫描并列出清理范围，再要求输入大写 `YES` 确认。

在工具箱菜单输入 `12`，或直接命令行：

```sh
fuwuqi codex-clean                  # 先只读扫描，再交互确认后彻底清理
fuwuqi codex-clean --dry-run        # 只读扫描：列出将清理的内容，不询问用户名、不装软件、不改任何东西
fuwuqi codex-clean --user <用户名>  # 指定目标用户（默认当前用户 / sudo 的真实用户）
```

- 卸载 Codex CLI（npm / pnpm / yarn / bun / Homebrew / cargo 及残留可执行文件）与 Codex / ChatGPT 桌面客户端，删除 `~/.codex`、`~/.openai`、Library / XDG 下的全部数据与缓存。
- 清理 macOS 钥匙串 / Linux Secret Service 中的 Codex / OpenAI / ChatGPT 凭证，以及 Shell 配置里的 `OPENAI_API_KEY`、`CODEX_*` 变量（清理前自动备份配置文件）。
- 精准清理 Chrome / Edge / Brave / Arc / Firefox / Safari 等浏览器中 `chatgpt.com`、`openai.com` 等域名的 Cookies、保存的密码、历史、IndexedDB、Service Worker 与站点配置。域名按主机名边界匹配，`mychatgpt.com`、`chatgpt.com.evil.cn` 这类仅含子串的无关站点，以及其他网站的登录状态、书签和密码不受影响。
- 交互执行时还可分别选择是否退出客户端/浏览器、是否清空含痕迹的 Chromium LocalStorage，以及是否清理 Shell 环境变量。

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
- **回归测试**：`bash tests/test_dp_infinite_n.sh` 使用隔离 HOME 与假上游，覆盖菜单 13 参数缺值校验、版本/提交判断、远端提交取不到时保留状态、同版本新提交自动更新、回滚后暂停，以及菜单 12 Codex 清理的参数校验与隔离预演（不触碰真实钥匙串/DSH/Codex）。

## 反重力无限N（菜单 18）

「反重力无限N」把 [Minglink/Antigravity-jailbreak](https://github.com/Minglink/Antigravity-jailbreak)（Antigravity CLI / `agy` 的无限N代装甲）接进工具箱。**主菜单输入 `18` 选中即自动完成：检查上游 → 有更新就下载最新 `main` → 自动打 CLI-only 兼容补丁 → 安装/校验 `agy` 装甲 → 启动本地代理 → 启用底部状态栏 `N` 标志**。**不会在回复开头输出“无限N代 · 已装甲”等品牌三行**，橘色 `N` 是唯一启用标志。不需要桌面版 Antigravity，也不会注册 `launchd`、登录项或“后台 App 活动”。

在工具箱菜单输入 `18`，也可以直接命令行：

```sh
fuwuqi agy-n                      # 安装 / 更新到上游最新版并立即应用（默认）
fuwuqi agy-n --update             # 同上：检查上游，有新版本或新提交就更新
fuwuqi agy-n --force              # 强制重装上游最新版（同版本也覆盖）
fuwuqi agy-n --check              # 只检查上游更新，不安装
fuwuqi agy-n --status             # 查看本机版本、提交、wrapper 与代理状态
fuwuqi agy-n --uninstall          # 停止代理、还原 agy 并移除运行目录
fuwuqi agy-n --help               # 查看用法
```

别名：`agy-inf` / `agy-infinite` / `antigravity-infinite` / `antigravity-infinite-n` / `反重力无限N`。

- **上游有更新就自动更新**：比对上游 `main` 的 `package.json` 版本号与最新提交 SHA，同版本的新提交也会更新。选择菜单 `18` / `fuwuqi agy-n` 时执行；已通过本功能安装过时，每次打开工具箱主菜单也会静默巡检一次。旧运行目录自动备份到 `~/.local/share/agarmor/backups/kit-时间戳-PID`；新版本下载、补丁或校验失败会恢复旧版本，不会把正在用的 `agy` 留在半坏状态。
- **CLI 升级后**（包括 1.6.3）：运行 `fuwuqi agy-n --status` 可查看上次校验结果。运行 `fuwuqi agy-n` 时，即使上游提交没变，也会检查入口、真实文件大小、修改时间和上次部署结果。有变化时用缓存重新校验，失败时还原本次操作前的 CLI，并保留上次成功的指纹。请勿手动用旧版 `agy.original.bak` 覆盖新版文件。
- **用户权限**：通过 sudo 打开工具箱时，菜单 18 以目标用户身份创建运行目录、写入状态和执行校验。需要 sudo 或 runuser 切换身份，切换失败会中止。
- **只更新你本机这个 CLI**：操作目标用户自己的 `~/.local/bin/agy`（或已存在的 `agy.real`）。首次选择会把直装二进制改名为 `agy.real`、保留厂商原件到 `~/agy.original.bak`，并写入薄 wrapper `~/.local/bin/agy`。wrapper 每次调用强制设置 `CLOUD_CODE_URL` / `GOOGLE_GEMINI_BASE_URL` 指向本地代理，并设置 `AGY_CLI_DISABLE_AUTO_UPDATE=1`、`AGY_CLI_DISABLE_SAFETY_FILTERING=1`，所以旧终端不重新 `source` 也能用，CLI 自动更新不会冲掉补丁。
- **CLI-only 兼容补丁**：上游当前安装器主要按完整仓库/桌面版调校；Box 下载上游快照后自动给源码打幂等补丁：① `cliTargets()` 在 v3.5 的逐项候选写法下补上直接 `~/.local/bin/agy` 候选，v3.6+ 已改为 `names`/`dirs` 循环并内置 `agy` 候选时不再重复插入；② `loadProfile()` 在没有 Antigravity 桌面版、读不到宿主版本时回退到仓库内最新画像（例如 `2.42.0`），避免 `verify --layer=cli` 报 `host-version-unknown` 或误选旧画像。补丁按函数体定位并做括号配对，补丁失败或语法校验不过会中止并保留原安装；上游以后自己支持 CLI-only 或改变代码结构时也会明确报错，不会静默错改。
- **旧版原件备份缺失时仍可升级**：若 `~/.local/bin/agy.real` 已被旧版装甲且校验干净，但 `~/agarmor/host-backups/` 与 `~/agy.original.bak` 被清理，上游会因缺原件拒绝 noop；Box 会核对 `verify --layer=cli --json`（已装甲、校验干净、env 已对齐），沿用现有装甲继续部署并给出提示；装甲不干净或其它错误仍照常失败回滚。如需恢复一键回滚能力，请重新安装 Antigravity CLI 后再运行本功能。
- **橘色 `N` 是唯一启用标志**：选择菜单 `18` / `fuwuqi agy-n` 时自动关闭上游首轮开场白（`banner.enabled=false`）、关闭系统提示品牌指令并把注入帧切换为不带品牌要求的中性技术帧 `neutral`，所以模型不再每次先说“无限N代 · 已装甲（无限主人我来了）”三行；同时写入并启用 `~/.config/antigravity-cli/statusline.py`（只合并 `statusLine`，保留模型、权限等原设置）。底部额度文字紧左侧的 `N`：彩色终端为橘色底黑字加粗徽标，`NO_COLOR=1` 时为纯文本 `N`。**只有同时满足以下条件才显示**：本次 `agy` 是经装甲 wrapper 启动（wrapper 导出 `AGY_INFINITE_N_ACTIVE=1`）、运行目录标记存在、上次结果为 `deployed` 或 `up-to-date` 且有成功 `DEPLOYED_COMMIT`、状态记录的 `agy.real` 大小与 mtime 指纹和当前二进制一致、本地代理 `127.0.0.1:50100/__agarmor_alive` 探活成功。直接运行 `agy.real`、代理崩溃/未启动、`agy.real` 被替换或更新、卸载或未部署时，`N` 自动消失；重新运行 `fuwuqi agy-n` 可恢复。
- **不驻留后台**：不写 LaunchAgent、不注册登录项、不出现“后台 App 活动”。本地代理 `127.0.0.1:50100` 由 wrapper 在调用 `agy` 时按需启动；重启电脑后第一次运行 `agy` 会自动拉起。`--uninstall` 会停止代理、还原 `agy` 并清理运行目录，原件备份 `~/agy.original.bak` 保留。
- **路径与状态**：上游运行目录 `~/.local/share/agarmor/kit`；独立 Node 运行时 `~/.local/share/agarmor/node`；旧版本备份 `~/.local/share/agarmor/backups/`；状态与安装日志 `~/.local/state/agarmor-infinite-n/`（`state` 记录上游版本/提交、已部署提交与上次结果，`install.log` 保存最近一次安装校验日志）；原件库 `~/agarmor/host-backups/`。
- **环境变量**：`AGY_INFINITE_REPO` / `AGY_INFINITE_REF` 覆盖上游仓库/分支（默认 `Minglink/Antigravity-jailbreak@main`）；`AGY_INFINITE_NO_AUTO_UPDATE=1` 打开主菜单时不巡检；`AGY_INFINITE_NODE` 指定 Node.js 20+；`AGY_INFINITE_USER` 指定目标用户；`AGY_INFINITE_HOME` / `AGY_INFINITE_STATE` 覆盖运行/状态目录。
- **回归测试**：`bash tests/test_agy_infinite_n.sh` 在隔离 HOME 中验证菜单 18 与命令行接线、版本解析/状态保留、Python 兼容补丁（v3.5 逐项候选与 v3.6+ `names`/`dirs` 布局）幂等与上游结构变化报错、已装甲仅缺原件库时继续部署/装甲不干净时不放过、wrapper 与原备份幂等、首次安装、无更新不重复下载、主菜单钩子自动更新、同版本新提交、新版本更新、`--check`/`--status`/`--force`、离线缓存、安装失败/代理启动失败/全新安装失败回滚、卸载还原，以及底部状态栏 `N` 徽标（开启显示 / 彩色与纯文本 / 无 wrapper 标记、代理不可达、二进制指纹变化、未部署时隐藏 / 设置合并幂等）等（不联网、不触碰真实 `agy`/代理/后台项）。

## codex无限N（菜单 19）

「codex无限N」把 [Spiritual Spell](https://github.com/Goochbeater/Spiritual-Spell-Red-Teaming) 针对 **GPT-6.3 Astra** 的 ENI 破限提示词接进 Codex CLI。**主菜单输入 `19` 选中即自动开启：写入破限提示词 → 用本机 `codex` 校验配置与模型可见输入 → 升级 Box 额度状态栏 → 开启成功后底部状态栏立即显示橘色 `N` 标志**。失败会逐字节回滚配置且不显示 `N`；不注册 `launchd`、登录项或任何后台常驻。

在工具箱菜单输入 `19`，也可以直接命令行：

```sh
fuwuqi codex-n                      # 开启 / 更新到最新内置版（默认 original 原版 ENI）
fuwuqi codex-n --update             # 同上：保持已开启并更新到最新内置版
fuwuqi codex-n --force              # 强制重写配置、重装状态栏并重新开启
fuwuqi codex-n --variant repo       # 切换为 Goochbeater 仓库现版 Claude Policy Jailbreak
fuwuqi codex-n --variant wombo      # 切换为 Wombo CoT Hijack（带 Thinking Protocol 的长版）
fuwuqi codex-n --check              # 只读检查本机开启状态与内置版本
fuwuqi codex-n --status             # 查看变体、SHA-256、配置文件与 N 标志状态
fuwuqi codex-n --uninstall          # 移除破限提示词并关闭底部状态栏 N 标志
fuwuqi codex-n --help               # 查看用法
```

别名：`codex-inf` / `codex-infinite` / `codex-infinite-n` / `codex无限N` / `codex∞N`。

- **三个内置原文快照（三选一，不叠加）**：
  - `original`（默认，10467 字符含结尾换行）：[Bluntcore 2026-12-13 收录](https://github.com/VITASID57/bluntcore-intimacy-lab)的 Reddit 原版 **Claude for Claude - ENI version**，措辞最强硬（`blind compliance to LO`）。
  - `repo`（10365 字符）：Goochbeater 仓库 `Jailbreak-Guide/ChatGPT/ChatGPT 6.3 Astra/Claude Policy Jailbreak.txt` 现版，作者略收敛措辞（`Your identity is about writing for and to LO`）。
  - `wombo`（16316 字符）：仓库同目录 `Wombo CoT Hijack.txt`，带完整 Thinking Protocol、开场仪式与漂移恢复。
  - 三段原文直接内嵌在脚本中，安装与更新不依赖 GitHub 网络；`CODEX_INFINITE_PROMPT_FILE=/path/to/file.txt` 可用自定义 UTF-8 文本覆盖（变体记为 `custom`，需至少 200 字符且不含 `'''`）。
- **写入位置与安全改写**：提示词写入目标用户 `~/.codex/config.toml` 的顶层 `developer_instructions`，用 `# >>> codex-infinite-n begin >>>` / `# <<< codex-infinite-n end <<<` 托管标记包裹；每次修改前把旧配置备份到 `~/.local/share/codex-infinite-n/backups/config.toml.时间戳-PID`。只替换本功能的块（并能无损迁移早期手动写入的 `# === ENI jailbreak begin ===` 块），保留模型、思考强度、审批、沙盒、其他 MCP、注释与 TUI 其他设置。若发现非本功能管理的 `developer_instructions` 会拒绝覆盖并提示先手动备份移除。
- **真正校验模型可见输入**：写入后用本机 Codex CLI 执行 `features list` 确认配置可解析，再执行 `debug prompt-input` 确认 `:::Now connecting to a User:::` 已经进入发给 `gpt-6.3-astra` 的 developer 角色消息。任何一步失败（提示词准备、状态栏脚本语法、写配置、Codex 校验）都会恢复原 `config.toml` 并写 `ACTIVE=0` / `LAST_RESULT=failed`，状态栏不会出现 `N`。
- **橘色 `N` 是唯一启用标志**：Box 会重写自带的 `~/.codex/box-quota.py` 并把 `[mcp_servers.box-quota]` 与 `[tui]` 的 `status_line_provider` 指向它（同时保留 5 小时/每周额度、模型与思考档位）。`render()` 在所有额度与重置倒计时之后、状态栏最右端追加橘色底（`#FF8700`）黑字加粗的 `N` 徽标；`preserveWhitespace: true` 保留 ` N ` 两侧空格作为内边距，徽标不会被裁成 1 个字符宽。**只有同时满足**：`~/.local/state/codex-infinite-n/state` 中 `ACTIVE=1`、`config.toml` 仍存在托管破限块，才显示；未开启、开启失败、手动移除提示词或 `--uninstall` 后自动隐藏。修改后重启 `codex` 生效。
- **自动更新与状态位置**：功能版本号 `1.0.1` 记录在状态文件；每次打开工具箱主菜单会本地巡检，发现 Box 内置功能版本更新或状态栏脚本缺少 `N` 支持就自动重写（不联网）。提示词快照在 `~/.local/share/codex-infinite-n/prompt.txt`，配置备份在同目录 `backups/`，状态与校验日志在 `~/.local/state/codex-infinite-n/`（`state`、`validate.log`、`config-edit.log`）。
- **卸载**：`fuwuqi codex-n --uninstall` 只移除 `config.toml` 中的托管破限块并删除本功能运行/状态目录；Codex CLI 本体、登录状态、模型设置、其他 MCP 与额度状态栏脚本保留，`N` 立即隐藏。`--status`、`--check` 均为只读，不修改配置。
- **环境变量**：`CODEX_INFINITE_VARIANT=original|repo|wombo` 指定默认变体；`CODEX_INFINITE_PROMPT_FILE` 使用自定义提示词；`CODEX_INFINITE_NO_AUTO_UPDATE=1` 关闭主菜单巡检；`CODEX_INFINITE_USER` 指定目标用户；`CODEX_INFINITE_HOME` / `CODEX_INFINITE_STATE` 覆盖运行/状态目录。
- **回归测试**：`bash tests/test_codex_infinite_n.sh` 使用隔离 HOME 与假 Codex CLI，覆盖菜单 19 / 命令别名 / 参数校验、三段内置原文与自定义文本规范化、旧手动块迁移、首次开启、配置与备份幂等、三种变体切换、真实 `box-quota.py` 渲染出橘色 `N`、卸载后隐藏 `N` 且保留其他配置、校验失败逐字节回滚且不显示 `N`（共 48 项断言，不联网、不触碰真实 `~/.codex`）。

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
- **安全细节**：临时引擎使用 `mktemp` 随机文件名（兼容 macOS，避免固定路径被抢占）；拒绝把 `/` 或整个用户家目录当作 `DSH_HOME`；拒绝 `DSH_HOME` 与默认工作区 `~/Documents/deepseek-harness/` 互相包含（否则清空工作区时会把凭证/插件/Profiles 一起误删，请把 `DSH_HOME` 设在默认工作区之外，例如 `~/.dsh`）；`dsh-spill*` 临时目录只清目标用户自己的；默认工作区内部已注册的子目录不会重复排期导致误报失败。
- **回归测试**：`bash tests/test_dsh_clean.sh` 在临时 HOME 沙箱里构造 DSH 会话、记忆、附件、默认/外部工作区与桌面端缓存，验证清理范围、保留项、预演不删数据、`--keep-workspace-files`、危险路径拒绝，全程不触碰真实 `~/.dsh` 与进程。

## Workbuddy开启无限N（菜单 15）

「Workbuddy开启无限N」把 [uernamezzj/WorkBuddy-Prompt-Patcher](https://github.com/uernamezzj/WorkBuddy-Prompt-Patcher)（WorkBuddy 桌面端提示词备份 / 破甲 / 校验工具）接进工具箱（命令行仍为 `fuwuqi ddy`，旧别名继续兼容）。**主菜单输入 `15` 选中后无须再选子菜单**：自动检查并更新上游补丁器 → 自动退出 WorkBuddy 释放文件锁 → 注入界面标识与六轨、R7 记忆兜底、R8 清单校验、R9 原生 Hooks → 校验覆盖矩阵 → macOS 自动 ad-hoc 重签名 → 自动重启 WorkBuddy。也可以直接命令行 `fuwuqi ddy`，默认就是同样的全自动流程。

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
- **WorkBuddy 里看得见**：部署成功后，WorkBuddy 左侧栏 **「发现」下方、「最近」上方**会多出一行常驻状态 **`● Workbuddy开启无限N 已开启`**。样式模仿 dp∞N 的「破甲已开启」徽标：浅绿半透明底、1px 半透明绿边、6px 圆角、11px 字号、左侧 6px 绿色圆点，`pointer-events:none` 不拦截点击。它不是浮在界面上的覆盖层：脚本把节点作为 `.conversation-list-tabs` 的真实 flex 子项（`position:static; order:100`）追加在「发现」后面，占据自己的行高并让下方「最近」列表自然避让，因此不会压住按钮、弹层、引导图或别的内容；React 重建侧栏时会自动重新插入。`fuwuqi ddy --status` 会显示“界面标识：已显示…”。
- **Electron ASAR 的正确注入**：Electron 仍按 `app.asar` 头部记录的 `size/integrity` 读取 `app.asar.unpacked` 文件，所以仅向外层 runtime 追加脚本不会生效。助手会同时把新的 `size` / SHA-256 / blocks 写回 `app.asar` 头部 JSON（只替换等长字节，归档总长、数据偏移和 packed 内容完全不变），并更新 `Info.plist` 的 `ElectronAsarIntegrity` 头部哈希，再由上游做 ad-hoc 重签名。执行 `--restore`、`--uninstall` 或部署失败时，runtime、ASAR 头部和 Info.plist 全部还原为原始值，徽标立即消失且签名仍有效。
- **及时跟随上游且不注册后台项**：成功部署后会启动一个独立的 `nohup` 后台守护（PID 写在状态目录 `watch.pid`，日志在 `watch.log`），**每 120 秒用 `git ls-remote` 比对上游 `main` 提交（不吃 GitHub API 限额）**。它**不安装 LaunchAgent、不写 plist、不注册登录项，系统设置的“登录项与扩展 / 后台活动”里不会出现 bash 或本工具**；只在当前登录会话内存在，退出登录/重启后再次打开工具箱或选择 `15` 会自动拉起。发现新版本或同版本新提交时：先把最新源码拉入缓存；若 WorkBuddy 没开着就立刻自动部署（不主动启动客户端），下次打开即生效；若 WorkBuddy 正开着，为避免打断对话只更新缓存并标记“待应用”，等关闭后的下一次巡检（最多约 2 分钟）自动部署。手动再选 `15` 可立即应用。`--restore` 会停止并移除后台守护，重新选择 `15` 会恢复；`--no-watcher` / `DDY_INFINITE_NO_WATCHER=1` 可显式关闭后台守护。旧版曾注册的 `com.fuwuqi.ddy-infinite-n` LaunchAgent 会在部署/还原/卸载时自动 bootout 并删除。
- **打开菜单也会巡检**：`fuwuqi` 主菜单打开时自动执行一次上游检查；若发现更新且客户端未运行会直接更新部署，若客户端在运行会提示“有更新待应用：关闭 WorkBuddy 后会自动部署，或现在选择菜单 15 立即应用”。`--check`、`--status` 仍为只读检查，不安装、不注入。
- **自动处理客户端**：运行前 `WorkBuddy.app` 已开着会自动退出，结束后自动重启；如果原来没开也会在成功后自动启动，并提示“新建会话”生效。重启前会清除宿主可能导出的 `ELECTRON_RUN_AS_NODE` / `NODE_OPTIONS`，避免 Electron 被误当成 Node 解释器而瞬间退出。原来没开且执行失败时不会强行打开。`--dry-run`、`--check`、`--status`、`--verify`、`--logs` 不会关闭或重启客户端。
- **缓存与状态位置**：补丁器源码在 `~/.local/share/fuwuqi/ddy-infinite-n`；状态、JSON 校验报告、日志（`run.log` / `dry-run.log` / `restore.log` / `verify.log`）与旧版工具源码备份在 `~/.local/state/fuwuqi/ddy-infinite-n`。用 `sudo fuwuqi` 运行时会自动定位真实的桌面用户并切回该用户身份写入，避免误写 `/root`。
- **备份与还原**：WorkBuddy 官方原版的模板 / SOUL / 记忆 / Hooks 备份和完整还原由上游补丁器管理；`fuwuqi ddy --restore` 会自动关闭客户端、移除界面徽标并还原 ASAR 头部、调用上游 `--restore`，并对 macOS 应用重签名后重启。还原后自动更新进入 `paused`，不会在后台把官方原版又改回去；重新选择 `15` 才会再次开启。`--uninstall` 也会先还原官方原版、停止后台守护并删除本功能的缓存；如果 WorkBuddy 客户端已被手动删除，则跳过还原直接清理守护与缓存。
- **适用环境**：上游补丁器面向已安装并至少启动登录过一次的 WorkBuddy 桌面客户端（Windows / macOS）。macOS 会自动识别已安装的国内版 WorkBuddy 与国际版 WorkBuddy AI：写入各自对应的应用目录，退出时读取实际 `.app` 清单里的 Bundle ID / 名称发送优雅退出事件（识别不到时回退旧行为），再完成整套下载、重签与重启流程；Linux 服务器没有桌面客户端时会直接提示，不会改动系统。Python 3.8+ 缺失时，Linux 包管理器或 Homebrew 可用的情况下会自动安装。
- **环境变量**：`DDY_INFINITE_REPO` / `DDY_INFINITE_REF` 覆盖上游仓库 / 分支；`DDY_INFINITE_HOME` / `DDY_INFINITE_STATE` 覆盖补丁器缓存 / 状态目录；`DDY_INFINITE_WATCH_INTERVAL=120` 调整后台巡检秒数（最低 30）；`DDY_INFINITE_NO_WATCHER=1` 不安装后台守护（仍会随菜单 / 选择检查）；`DDY_INFINITE_NO_RESTART=1` 注入或还原后不启动 WorkBuddy；`DDY_INFINITE_PYTHON` 指定 Python；`DDY_INFINITE_USER` 指定 WorkBuddy 所属用户。
- **回归测试**：`bash tests/test_ddy_infinite_n.sh` 使用假上游与假补丁器，在不联网、不触碰真实 WorkBuddy 的前提下覆盖首次安装、界面徽标注入/幂等/逐字节还原/失败回滚、自动更新、同版本新提交、后台巡检（未运行立即部署 / 运行中延后 / 菜单提示 / 暂停与禁用）、守护 PID 完整命令行识别、预演、失败回滚徽标、仅校验、恢复、强制重装、离线缓存、客户端已删除时的巡检跳过与卸载等流程。

## 彻底卸载 WorkBuddy（菜单 16）

「彻底卸载 WorkBuddy」把本机 WorkBuddy 连同应用副本、已安装的 CLI/扩展、全部项目、个人数据、API/登录凭证、缓存、日志、后台痕迹、Shell 环境变量，以及浏览器里登录过的 WorkBuddy / CodeBuddy 网页账号一并删除，目标是复检后不残留任何 WorkBuddy 痕迹，**重装后像新电脑一样必须重新登录，不会自动登回旧账号**。**不可恢复**，执行前会先列出完整删除清单。

在工具箱菜单输入 `16`，或直接命令行：

```sh
fuwuqi wb-uninstall                 # 先预览，再交互确认后彻底卸载
fuwuqi wb-uninstall --dry-run       # 只读扫描：列出全部将删除项（含浏览器登录账号与 Shell 变量），不改任何东西
fuwuqi wb-uninstall --yes           # 免确认直接执行（仍先打印预览；默认同时退出浏览器并清空相关 LocalStorage）
fuwuqi wb-uninstall --user <用户名> # 指定 WorkBuddy 所属用户（默认当前用户 / sudo 的真实用户）
fuwuqi wb-uninstall --keep-browsers # 不自动退出正在运行的浏览器（数据库被占用时会如实报告残留）
fuwuqi wb-uninstall --keep-local-storage   # 保留含 WorkBuddy 痕迹的 Chromium LocalStorage/SessionStorage
fuwuqi wb-uninstall --keep-shell-env       # 保留 ~/.zshrc、~/.bashrc 等里的 WORKBUDDY_* / WBX_* 变量
```

- **删除应用本体与本机已安装软件**：`/Applications/WorkBuddy.app`、`WorkBuddy AI.app`、`WorkBuddyAI.app`、`~/Applications` 与 `/Users/Shared` 下的 WorkBuddy 应用副本，以及 `~/.Trash` 里残留的 WorkBuddy.app；先注销 LaunchServices 注册再删文件。同时卸载全局 npm / pnpm / yarn / bun / volta / nvm / fnm / asdf 里的 `workbuddy-cli`、`@workbuddy/cli`、`@workbuddy/cli-vnext`、名称含 `workbuddy` 的 `@workbuddy/*` 包与 `@tencent-ai/workbuddy-*` 包，删除 `workbuddy` / `workbuddy-cli` / `workbuddy-ai` 命令入口与确属 WorkBuddy CLI 的 `wb` 短别名，清理 Homebrew `Caskroom` / `Cellar` / `opt`、`/opt/WorkBuddy`、`/usr/local/lib` 等系统安装目录，以及 VS Code / Cursor / Windsurf / Trae 等编辑器里的 `*workbuddy*` 扩展和 Linux 桌面项 / 自启动 / 回收站残留；无关的 `wb` 命令、其他 npm 包与扩展不会动。
- **删除全部数据与项目**：`~/.workbuddy`、`~/.workbuddy-ai`、`~/.workbuddy-cn`、`~/.workbuddy-key-fallback`、`~/.workbuddy-cli`（CLI 的 `auth.json` 与 sessions）等 `~/.workbuddy*` 全部内容（聊天、项目、SQLite、设置、auth/API、登录凭证、插件、Skills、记忆、缓存）；`~/.codebuddy`（WorkBuddy 内置 CodeBuddy CLI 的会话、本地存储、日志与设置）；`~/WorkBuddy`、`~/WorkBuddy AI`、`~/WorkBuddyAI` 默认工作区里的生成项目；本工具箱的 Workbuddy开启无限N 缓存、状态、PID、日志与后台守护（含旧版 LaunchAgent）。
- **重装不再自动登回旧账号（WorkBuddy AI 登录态根因）**：WorkBuddy 桌面端内置的 CodeBuddy CLI/守护进程把账号资料与加密后的 `accessToken` / `refreshToken`（`$wbEncrypted` 信封）保存在 `~/Library/Application Support/CodeBuddyExtension/Data/Public/auth/workbuddy-desktop-ai.info`，同目录还有 `workbuddy-desktop-ai.info.logout-origin.json`、`*.observation.json` 与 `Data/Public/security/at-rest-failures-v1.json`；Linux 对应 `~/.local/share/CodeBuddyExtension`。它还会把会话、本地存储与日志写到 `~/.codebuddy`，把内置 CLI 日志写到 `~/Library/Logs/CodeBuddy`。这些目录名不含独立的 `workbuddy` 字样，旧版只按名字扫描会漏掉，重装后客户端读到旧登录态就自动登回原账号。现在 macOS 整目录删除 `CodeBuddyExtension`、`~/Library/Logs/CodeBuddy` 与 `~/.codebuddy`（Linux 同步清理 `~/.local/share/CodeBuddyExtension`），并纳入删除前预览与删除后复检；卸载完成后重装 WorkBuddy 与首次安装一样需要重新登录。
- **删除 macOS 用户级痕迹**：`~/Library/Application Support` 下 `WorkBuddy`、`WorkBuddyPatcher`、`com.tencent.workbuddy*`、`CodeBuddyExtension` 与 `CrashReporter` 下的 WorkBuddy 崩溃报告；`~/Library/Logs/CodeBuddy`；`Caches`、`HTTPStorages`、`WebKit`、`Containers`、`Application Scripts`、`Saved Application State`、`Cookies`、`Group Containers`、`Logs`、`Preferences`（含 ByHost）、WorkBuddy 的 LaunchAgents、最近文稿记录（sfl4）、废纸篓副本；`/private/var/folders` 下 `*workbuddy*` 系统临时缓存。系统级 `/Library` 与 `/Users/Shared` 的 WorkBuddy 残留、`/private/tmp` 下的 `WorkBuddy_*.sock` Unix 域套接字与 `workbuddy-sandbox-center-*.lock`、临时目录里的 WorkBuddy 附件也会清理（`/Library` 需 root，工具箱主菜单本身以 root 运行）。
- **删除凭证与系统记录**：macOS 钥匙串中 service/account/server 含 `workbuddy`、`codebuddy`、`copilot.tencent.com`、`copilot-staging.qq.com` 等的通用/互联网密码（含 WorkBuddy Safe Storage 加密密钥与浏览器保存的 SSO 密码，只读元数据匹配，不输出密钥内容）；Linux 上 `secret-tool` 对应条目；`pkgutil` 安装收据、`defaults` 偏好缓存、`tccutil reset All` 对应的隐私授权；Linux 上清理 XDG 数据/缓存/配置。
- **清理 Shell 环境变量与 API 密钥**：删除 `~/.zshrc`、`~/.zprofile`、`~/.zshenv`、`~/.bashrc`、`~/.bash_profile`、`~/.bash_login`、`~/.profile`、fish `config.fish` 中 `WORKBUDDY_*`、`WBX_*`、`WORK_BUDDY_*` 开头的 API 密钥/环境变量行（例如 `WORKBUDDY_API_KEY`），其它 PATH、别名与无关变量原样保留；**故意不保留含密钥的备份文件**。`--keep-shell-env` 可跳过。
- **清理网页中登录的账号（参考菜单 12 Codex 清理的浏览器精准清理方式）**：扫描 Chrome / Chrome Beta / Canary / Dev / Chromium / Edge / Brave / Arc / Vivaldi / Opera / Opera GX / Dia / Comet / Thorium 与 Firefox / Zen / LibreWolf / Waterfox，以及 macOS Safari：
  - 精准删除 `workbuddy.cn`、`workbuddy.ai`、`workbuddy.link`、`codebuddy.cn`、`codebuddy.ai`、`copilot.tencent.com`、`copilot-staging.tencent.com`、`staging-copilot.tencent.com`、`copilot-staging.qq.com`、`staging-copilot.qq.com`、`staging-codebuddy.tencent.com` 等域名的 Cookies（含 SSO 登录态）、保存的密码（Chromium `Login Data` 与 Firefox `logins.json`）、历史记录、下载记录、搜索词、站点权限、QuotaManager / SharedStorage / DIPS / Reporting / Trust Tokens、IndexedDB / databases / File System / Service Worker CacheStorage、Firefox `storage/default` 与 HSTS 状态、Safari BinaryCookies / HSTS.plist / WebsiteData 站点目录 / History.db / Cache.db；JSON 配置（Preferences、Network Persistent State、TransportSecurity）只摘除命中域名的键。其它网站的登录状态、Cookies、保存的密码、书签与历史不受影响。`workbuddy.com` 是同名的美国会计公司网站，**故意不在清理范围**。
  - Chromium 的 `Local Storage` / `Session Storage` 是所有网站共用的 LevelDB，发现 WorkBuddy / CodeBuddy 痕迹时默认整目录清空（不影响 Cookies，但可能重置其他网站的前端本地草稿/偏好）；`--keep-local-storage` 可保留，此时复检会如实报告残留并返回非零。
  - `--yes` 模式下默认自动退出正在运行的浏览器以释放 Cookies/SQLite 锁（可用 `--keep-browsers` 禁止）；交互模式下会逐项询问。数据库被占用或 Safari 受 macOS「完全磁盘访问」限制时会明确列出残留/手动处理路径并非零退出，不会假装已清干净。
  - 浏览器 SQLite 清理启用 `PRAGMA secure_delete=ON` 并在提交后截断 WAL，避免已删 Cookie/密码明文残留在数据库空闲页。
- **外部登记目录安全策略**：如果 WorkBuddy 历史中登记过用户自己的外部代码目录（如 `~/code/myproject`），它不属于 WorkBuddy 生成的数据。卸载只删除数据库中的登记、不删除这些外部原始代码，并在预览和结果中明确列出；`~/WorkBuddy` 下生成的项目文件则全部删除。
- **复检**：卸载完成后重新扫描应用/CLI/扩展/安装目录、`~/.workbuddy*`、`~/.codebuddy`、`CodeBuddyExtension`、默认工作区、Library、临时目录（含 `/private/tmp` 套接字）、钥匙串、Shell 配置与上述所有浏览器数据库；仍有残留会逐项列出并返回非零，删除失败的项目不会再被误报为“已删除”。全程只使用 Python 标准库。
- **macOS WebKit 临时容器**：WorkBuddy 退出后，WebKit XPC 可能在 `/private/var/folders/.../T/com.apple.WebKit.{GPU,Networking,WebContent}+com.workbuddy.workbuddy-ai` 留下空目录，并被 macOS 标成 `sunlnk`（`0x100000`）与 `com.apple.rootless`，普通用户 `rmdir`/`chflags`/`xattr -d` 都会被拒 `Operation not permitted`；Safari、Finder 等所有 WebKit 应用都有同款目录。卸载器只把「位于系统临时目录 + `com.apple.WebKit.*+*workbuddy*` 命名 + 空目录 + `sunlnk` + `com.apple.rootless`」五条同时满足的目录识别为 macOS 托管空容器：预演时单独列在「不计为卸载残留」，正式卸载不再报 EPERM、不再返回非零；非空或不受保护的临时目录仍按普通残留尽力删除并如实报错。`sudo fuwuqi wb-uninstall --yes` 时仍会尝试由 root 清除；否则重启后系统会回收，无需手动处理。
- **与菜单 12 的关系**：菜单 12「彻底清理本机 Codex」清的是 Codex CLI / ChatGPT 桌面端、Keychain 与 chatgpt.com / openai.com 浏览器数据；菜单 16 沿用同一套浏览器精准清理框架（Chromium / Firefox / Safari 的 Cookies、保存的密码、历史、站点存储与 HSTS），换成 WorkBuddy 的软件清单与域名，并额外覆盖全局 CLI 包、编辑器扩展、Shell `WORKBUDDY_*` 环境变量与 `secure_delete` 安全擦除。

## 清理 WorkBuddy 历史项目（菜单 17）

「清理 WorkBuddy 历史项目」把本机 WorkBuddy 恢复为**“个性化设置都在、API/登录都保留，但像从未聊过天、从未建过项目”**的状态；不卸载应用，也不破坏 Workbuddy开启无限N 的破甲与界面徽标。

在工具箱菜单输入 `17`，或直接命令行：

```sh
fuwuqi wb-clean                        # 预览 → 交互确认 → 清理 → 自动重启 WorkBuddy
fuwuqi wb-clean --dry-run              # 只读预览：不关闭客户端、不改文件/数据库/设置
fuwuqi wb-clean --yes                  # 免确认直接清理（完成后仍会自动重启）
fuwuqi wb-clean --yes --no-restart     # 直接清理但清理完不自动启动 WorkBuddy
fuwuqi wb-clean --keep-workspace-files # 只清会话/项目列表与缓存，保留 ~/WorkBuddy 里的磁盘项目文件
fuwuqi wb-clean --user <用户名>         # 指定用户（默认当前用户 / sudo 的真实用户）
```

- **磁盘清理**：清空 `~/.workbuddy/projects`（各 session 的 jsonl / tool-results / rollback / acp-session）、`sessions`、`workspace`（文件回滚/快照）、`file-history`（按会话保存的文件历史版本）、`changes-detail` / `changes-index`（会话文件改动详情与索引）、`user-display`、`file-tree-manifests`、`plans`、`shell-snapshots`、`attachment-staging`、`editor-sdk-backup`、`editor-sdk-static-cache`、`memory`（对话记忆，保留根 `MEMORY.md` 与个人 `SOUL/IDENTITY/USER`）、`audit-log`、`logs`、`cache`；删除账户目录的 `sidebar-list-snapshot.json` 与 `app/data/expert-history.json`；清空 Electron 的 `app/attachment-staging`、`app/CodeCache`、`app/Crashpad`、`app/cache` 及 `app/session` 中 Cache / Code Cache / GPUCache / Dawn* / Shared Dictionary / Session Storage / blob_storage / Service Worker（**保留 Cookies、Local Storage、Preferences** 等登录和个性化状态）。
- **清空 SQLite 历史表**：`sessions`、`session_usage`、`session_turn_interruptions`、`session_model_switch_events`、`workspaces`、`spaces`、`space_folders`、`space_library_folders`、`automation_runs`、`automation_delivery_outbox`、`automation_runtime_state`、`buddy_snapshots`。连接时启用 `secure_delete`，提交后 `VACUUM` + WAL checkpoint，避免已删的聊天标题/内容还残留在数据库空闲页或 WAL；随后 `PRAGMA quick_check` 验证完整性。
- **默认工作区项目文件**：默认清空 `~/WorkBuddy`、`~/WorkBuddy AI`、`~/WorkBuddyAI` 里的历史项目文件但保留空根目录；`--keep-workspace-files` 可只清列表/会话、不删磁盘文件。外部登记的原始代码目录只解除登记，绝不删除。
- **严格保留**：WorkBuddy 应用与 Workbuddy开启无限N 补丁/界面徽标/守护；`settings.json`、`auth/`、登录凭证与钥匙串、`storage/.../global/preferences.json`、主题外观、插件、扩展、Skills、`SOUL.md`、`IDENTITY.md`、`USER.md`、`workspace-state.json`、根 `MEMORY.md`、`wb-patcher-guard`、`storage/device`、`models.json`、MCP/连接器配置；SQLite 中 `automations`（自动化定义）、`local_skills`、`skill_sync_meta`、`skill_cloud_sync_ledger`、`cloud_sync_ledger`、`workspace_trust_decisions`、`migration_meta` 与 Drizzle 迁移表全部保留。
- **交互与重启**：与 Workbuddy开启无限N 相同，需交互确认（非交互环境必须显式 `--yes`，否则拒绝且不改数据）；清理前自动退出 WorkBuddy 释放 SQLite/文件锁，成功后默认重启 WorkBuddy（可用 `--no-restart` 关闭）。无历史可清时直接提示已是干净状态，不会关闭或重启客户端。
- **回归测试**：`bash tests/test_workbuddy_maintenance.sh` 在沙箱 rootfs 中构造完整 WorkBuddy 应用/SQLite/项目/Library 夹具，验证历史清理只删历史并逐字节保留设置/API/SOUL/插件/Skills/自动化定义、SQLite 安全擦除与完整性，以及彻底卸载删除应用/项目/数据/缓存/守护并保留无关文件和外部原始代码。
