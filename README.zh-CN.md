# cli-sbx — 用 bwrap 沙箱化 AI coding CLI

[English](README.md)

在 Linux（bubblewrap ≥ 0.6、unprivileged user namespaces 可用）上把多个
AI coding CLI（Qoder、Claude Code、CodeBuddy、Pi、OpenCode、Gemini、Kimi、
ZCode、DeepSeek Harness、Oh My Pi 等）放进最小权限沙箱运行，同时保留
**登录态、状态持久化与自更新**。

> **仅支持 Linux。** 不支持 macOS / Windows。脚本依赖 unprivileged user namespaces；
> 可用 `--dry-run` 只打印命令而不执行。

## 快速开始

```sh
git clone https://github.com/Aer-Light-Work/cli-code-agent-bwrap.git cli-sbx
cd cli-sbx
./install.sh                      # 默认安装到 ~/.local/bin
export PATH="$HOME/.local/bin:$PATH"
sbx claude --dry-run              # 第一个示例：只打印 bwrap 命令
sbx claude --continue             # 正常使用：flag 之后的参数原样传给 CLI
```

前置条件：

- Linux、**bubblewrap ≥ 0.6**（`bwrap`）且 unprivileged user namespaces 可用
  （`kernel.unprivileged_userns_clone` / `user.max_user_namespaces` 不为 `0`）
- **bash 4+**
- GNU coreutils 的 `realpath`、`readlink`

不安装也能直接用 clone 里的脚本，例如 `./sbx.sh codebuddy --dry-run` 或
`./claude-sbx.sh --help`。安装到其他位置：`./install.sh --prefix /opt/cli-sbx`
（或 `PREFIX=... make install`）；`make uninstall` 可卸载。

## 文件

| 脚本 | 作用 |
|---|---|
| `sbx.sh` | 统一入口：`./sbx.sh <profile> [flags] [CLI args...]`，另有 `./sbx.sh daemon <cmd> [name]` 管理常驻服务（`claudecode` 是 `claude` 的别名） |
| `qoder-sbx.sh` / `claude-sbx.sh` / `codebuddy-sbx.sh` | 各 CLI 的薄配置层 |
| `profiles/*.sh` | 纯 `SBX_*` 数据片段，共 11 个 profile（含 `dsh`、`omp`） |
| `sbx-lib.sh` | 共享库（flag 解析、可复用的 bwrap 组装、env 透传、daemon 运行时） |
| `install.sh`、`Makefile` | 安装/卸载及 test、lint 目标 |
| `tests/`、`.github/workflows/ci.yml` | bats 测试与 CI |
| `examples/` | 示例 wrapper 与 flag 用法 |

## 模型（隐私优先）

- **沙箱不是整根文件系统**：只挂一份最小只读系统视图 —— `/usr`、`/etc`、`/opt`（存在才挂）
  与 merged-usr 所需的 `/bin` `/lib` `/lib64` 等（宿主是符号链接则复刻，是目录则只读绑定）。
- **真实 home 完全不可见**：宿主 `/home`、`/root`、`/var`、其他项目全部无法读取。
  `/etc/machine-id` 用空文件遮蔽；systemd-resolved 的 `/etc/resolv.conf` 符号链接目标会自动补挂，DNS 正常。
- **沙箱内 `$HOME` = `/sbxhome`**：一个持久 overlay（默认宿主
  `~/.local/share/cli-sbx/<cli>/home`）。下面列出的白名单目录以读写方式绑定到 overlay 的对应相对位置，
  登录态/更新落回**真实宿主目录**。
- 敏感项默认遮蔽：`~/.ssh`、`~/.gnupg`、`~/.aws`（`--show ~/.ssh` 可只读放行）。
- namespace：`user/pid/ipc/uts` 隔离；`--clearenv` + 环境变量白名单透传；
  `--dev /dev --proc /proc --tmpfs /tmp --tmpfs /run --die-with-parent --new-session`。
- **网络默认共享**（API 与更新必需）；`--no-net` 才是网络边界，但也会让 API 调用和下载失败。

### 状态目录：`--state-dir DIR`

换一种持久化模式：**不触碰真实 `~/.xxx`**，所有设置/登录态/自更新全部落在 `DIR/home/`，
overlay 也从 `DIR/home` 挂载。适合「一份干净的独立环境」，或隔离不同项目/机器的凭据。

```sh
./claude-sbx.sh --state-dir ~/sbx/claude     # 登录态在 ~/sbx/claude/home/.claude
./claude-sbx.sh --install --state-dir ~/sbx/claude
```

`SBX_STATE_DIR` 等价于 `--state-dir`，且与 `SBX_HOME_OVERRIDE` 互斥。

### 安装也在沙箱内：`--install`

在同一个沙箱边界内执行官方安装器（网络、文件系统同样受限）：

| CLI | 安装命令（沙箱内执行） |
|---|---|
| claude | `npm install -g --prefix /sbxhome/.local @anthropic-ai/claude-code` |
| codebuddy | `npm install -g --prefix /sbxhome/.local [--registry=...] @tencent-ai/codebuddy-code` |
| qoder | 官方脚本 `curl -fsSL https://qoder.cn/install \| bash`（宿主机）；沙箱内 `--install` 先把脚本下载到 `/sbxhome/tmp/qoder-install.sh`，再执行 `bash /sbxhome/tmp/qoder-install.sh --quiet --force` |

默认模式下安装写真实白名单目录；配合 `--state-dir` 则完全落进状态目录。
Claude 与 CodeBuddy 的 registry 都作为单个 argv 参数传入并经过字符校验；
Qoder 的官方脚本在安装时拉取代码，见下方安全说明。

npm 慢或拉取失败时走镜像：

```sh
SBX_NPM_REGISTRY=https://registry.npmmirror.com ./claude-sbx.sh --install
```

`SBX_NPM_REGISTRY` 同时适用于 Claude 与 CodeBuddy。对任意 npm 安装，还可以把
`-e npm_config_registry=<url>` 传给 wrapper，该变量会透传进沙箱，并对沙箱内
每一次 npm 安装生效：

```sh
./claude-sbx.sh -e npm_config_registry=https://registry.npmmirror.com --install
```

### 可写白名单（原生更新支持）

只绑定下列必要的宿主子目录读写，**不是**整个 `~/.local` 或 `~/.npm`：

| CLI | 读写绑定 | 更新路径 |
|---|---|---|
| qoder | `~/.qoder-cn`、`~/.qodersec`、`~/.cache/qoder-cn-updater`、`~/.local/bin` | 官方安装器将版本化二进制写到 `~/.qoder-cn/bin`，入口链接写到 `~/.local/bin`；自更新写 `~/.qodersec/bin` |
| claude | `~/.claude`、`~/.claude.json`、`~/.local/bin`、`~/.local/share/claude`、`~/.local/state/claude`、`~/.config/claude` | 原生安装器/`claude update` 写 `~/.local/bin`、`~/.local/share/claude` |
| codebuddy | `~/.codebuddy`、`~/.local/bin`、`~/.local/lib/node_modules`、`~/.npm/_cacache`、`~/.npm/_logs`、`~/.npm/_npx`、`~/.config/codebuddy` | user-prefix `npm i -g --prefix ~/.local` |
| dsh | `~/.dsh`、`~/.local/bin`、`~/.local/lib/node_modules`、`~/.npm/_cacache`、`~/.npm/_logs`、`~/.npm/_npx` | 按需 `npx @deepseek-ai/dsh`（无需 `--install`） |
| omp | `~/.omp/agent`、`~/.local/bin`、`~/.local/lib/node_modules`、`~/.npm/_cacache`、`~/.npm/_logs`、`~/.npm/_npx` | `npm i -g --prefix ~/.local @oh-my-pi/pi-coding-agent` |

`--state-dir` 模式下这张表映射到 `DIR/home/<相对路径>`，不绑定真实目录。

## 常驻 daemon（`sbx daemon`）

有些工具是长期运行的服务而非交互式 CLI。支持 daemon 的 profile 可以让一个沙箱跨多次调用常驻。
AF_UNIX socket 放在 `/sbxhome/run/<name>.sock`，也就是**共享持久 overlay 内部**：所有客户端沙箱
都把同一 overlay 挂到 `/sbxhome`，因此即使 user/PID/IPC namespace 互相隔离也能看到该 socket ——
socket 只需要 mount 可见，不需要共享网络 namespace。

对声明支持的 profile，daemon **默认开启**；用 `--no-daemon` 或 `SBX_DAEMON=0` 主动关闭
（flag 优先于环境变量）。不支持 daemon 的 profile 完全忽略这两个选项。daemon 沙箱仍保留
`user/pid/ipc/uts` namespace 与最小只读挂载视图，只是去掉了 `--die-with-parent`（延长生命周期），
并且默认不挂 workspace、不接受 `--allow-write`。

```sh
sbx daemon list                 # 列出支持 daemon 的 profile（目前：dsh）
sbx daemon start dsh            # 启动（已运行则复用）常驻服务
sbx daemon status dsh           # 查看 pid 与 socket/端口就绪状态
sbx daemon restart dsh
sbx daemon stop dsh
sbx daemon stop --all           # 停止所有运行中的 daemon
sbx dsh                         # 同一个 daemon 支撑的 profile
sbx dsh --no-daemon             # 前台运行，退出即停
```

HTTP 类 daemon（设置了 `SBX_DAEMON_PORT`）刻意**不加 `--unshare-net`**，这样宿主浏览器才能访问
回环端口；因此这类服务必须只绑 `127.0.0.1`，绝不能绑 `0.0.0.0`。pidfile 与日志放在
`~/.local/share/cli-sbx/<name>/run/`，权限 600；socket 只存在于 `/sbxhome` 内。

> **重要**：使用 `--state-dir DIR`（或 `SBX_STATE_DIR`）时，daemon 与所有客户端必须传**同一个** `DIR`。
> 否则它们各自 backing 的 `/sbxhome` 是不同宿主目录，socket 就不可见。

### DeepSeek Harness（`dsh`）

纯 WebUI，不是交互式 CLI。`npx` 按需拉取运行，所以没有可 `--install` 的内容：

```sh
export DEEPSEEK_API_KEY=...
sbx daemon start dsh            # 然后浏览器打开 http://127.0.0.1:3080
```

### Oh My Pi（`omp`）

Pi 同族但独立的 coding agent。`omp` 二进制来自 `@oh-my-pi/pi-coding-agent`
（`oh-my-pi` 包是另一个增强框架），依赖 Bun 运行时。状态在 `~/.omp/agent`（只放行该子树读写）。
它没有内置权限系统，bwrap 是唯一边界 —— workspace 建议用 `--ro`。

```sh
sbx omp --install               # npm i -g --prefix /sbxhome/.local @oh-my-pi/pi-coding-agent
sbx omp --ro -- --help
```

## 用法

脚本 flag 解析到第一个未知参数或 `--` 为止，之后全部原样透传给 CLI；
其余（非本脚本已知 flag）也透传。当前目录自动挂到沙箱 `/workspace`（读写）且作为 cwd。

```sh
./qoder-sbx.sh                              # 交互模式，cwd → /workspace
./qoder-sbx.sh -- -p "explain this repo"    # 显式分隔
./claude-sbx.sh --continue                  # --continue 不是脚本 flag → 透传给 claude
./sbx.sh codebuddy --ro                     # 当前目录只读挂载
./qoder-sbx.sh -w ~/projects/demo           # 挂载指定目录到 /workspace
./qoder-sbx.sh -r ~/notes                   # 额外可写路径
./qoder-sbx.sh --show ~/.ssh                # 放行 ~/.ssh（只读）
./qoder-sbx.sh --sys /sys                   # 额外只读系统路径
./qoder-sbx.sh --bind ~/src:/mnt/src        # 原始读写绑定到另一目标
./qoder-sbx.sh --shell                      # 进沙箱调试 shell
./qoder-sbx.sh --dry-run                    # 只打印 bwrap 命令行
```

常用 flag：`-w/--workspace[=DIR]`、`--no-workspace`、`--keep-cwd`、`--ro`、
`--no-net`、`--state-dir DIR`、`--install`、`--no-daemon`、`-r/--allow-write PATH`、
`--bind SRC[:DEST]`、`--sys PATH`、`--hide PATH`、`--show PATH`、`-e VAR[=VAL]`、
`--bin PATH`、`--shell`、`--dry-run`、`-h`。

`--bind SRC[:DEST]` 的 `DEST` 默认是 `SRC`；`DEST` 为绝对路径时，`SRC` 里的冒号会被保留；
相对 `DEST` 无法与 `SRC` 中的冒号区分，因此源路径含 `:` 时请使用绝对目标路径。
`--no-workspace` 时不挂 `/workspace`，沙箱 cwd 为 `/sbxhome`（该模式下宿主 cwd 不可见）。

## 配置项一览

| 变量 | 默认值 | 含义 |
|---|---|---|
| `--bin PATH` / `SBX_FORCE_BIN` | 无 | 最高优先级二进制路径，支持 `~` 与相对路径 |
| `QODER_BIN`、`CLAUDE_BIN`、`CODEBUDDY_BIN`、`DSH_BIN`、`OMP_BIN` | 无 | 各 CLI 的二进制覆盖，支持 `~` 与相对路径 |
| `SBX_BIN_OVERRIDE` | 无 | 给没有专用变量的自定义 wrapper 使用的通用覆盖 |
| `SBX_NAME`、`SBX_DISPLAY_NAME` | wrapper 设置 | wrapper id 与显示名 |
| `SBX_BIN_CANDIDATES`、`SBX_PATH_PROBES` | wrapper 设置 | 探测顺序：候选路径，再 PATH 命令 |
| `SBX_RW`、`SBX_ENV` | wrapper 设置 | 读写白名单路径 / 额外透传的 env 变量名 |
| `SBX_INSTALL_HINT` | wrapper 设置 | 找不到二进制时的提示 |
| `SBX_INSTALL_CMD`、`SBX_INSTALL_ARGV` | wrapper 设置 | 安装命令字符串（`bash -c`）或 argv 数组（推荐） |
| `SBX_STATE_DIR` | 无 | 等价于 `--state-dir` |
| `SBX_HOME_OVERRIDE` | `~/.local/share/cli-sbx/<cli>/home` | `/sbxhome` 的宿主 backing 目录；与 `--state-dir` 互斥 |
| `SBX_SYS_EXTRA` | 无 | 额外只读系统路径 |
| `SBX_MASK` | `.ssh .gnupg .aws` | 默认遮蔽的 `$HOME` 相对路径 |
| `SBX_NPM_REGISTRY` | 无 | npm 安装器使用的 registry URL/主机名 |
| `SBX_DAEMON` | `1` | 设为 `0` 关闭 daemon；`--no-daemon` 优先 |
| `SBX_DAEMON_SUPPORT` | `0` | profile 标记，仅 `1` 时启用 daemon 行为 |
| `SBX_DAEMON_CMD` | profile 设置 | daemon 执行的 argv 数组（如 `npx @deepseek-ai/dsh web ...`） |
| `SBX_DAEMON_SOCKET` | `run/<name>.sock` | 相对 `/sbxhome` 的 socket 路径 |
| `SBX_DAEMON_PORT` | 无 | HTTP 端口；设置后不加 `--unshare-net`，宿主可访问回环 |
| `SBX_DAEMON_READY` | 无 | 可选的宿主侧就绪探测命令（`bash -c`） |
| `SBX_DAEMON_ENV` | 无 | 仅转发给 daemon 的额外 env 变量名 |
| `SBX_DAEMON_RUN_DIR` | `~/.local/share/cli-sbx/<name>/run` | pidfile/日志的宿主目录（权限 600） |
| `SBX_DIR` | 脚本所在目录 | 内部变量：由 `BASH_SOURCE` 解析，保证 wrapper 找到 `sbx-lib.sh` |

`--clearenv` 后仅透传白名单（USER/TERM/LANG、代理与下方 API 变量）以及 `-e` / `SBX_ENV` 追加项。

## 隐私 / 安全说明

- **密钥默认透传进沙箱**：`ANTHROPIC_API_KEY`、`ANTHROPIC_AUTH_TOKEN`、
  `ANTHROPIC_BASE_URL`、`ANTHROPIC_MODEL`、`CLAUDE_CODE_OAUTH_TOKEN`、
  `CLAUDE_CODE_USE_BEDROCK`、`AWS_BEARER_TOKEN_BEDROCK`、`CODEBUDDY_API_KEY`
  与代理变量都在白名单中，**沙箱内代码可以读到它们**。文件系统边界不是密钥边界；
  `--no-net` 只在你能接受 API 调用失败时使用。
- **供应链风险**：Claude 的 `--install` 从 npm registry 拉取包；registry、包或 TLS 路径被攻陷时
  可能下发恶意代码。推荐在宿主机从可信来源安装，并先审查安装内容。Qoder 的 `--install`
  会从 `https://qoder.cn/install`（会跳转到 `static.qoder.com.cn`）下载并执行官方安装器；
  站点或 TLS 链路被攻陷时同样可能下发恶意代码。不想执行远程脚本时，可用 `--bin` /
  `$QODER_BIN` 指向可信二进制。
- **daemon 只延长生命周期，不削弱隔离**：daemon 沙箱仍保留 user/pid/ipc/uts namespace 与最小
  只读系统视图，只是去掉了 `--die-with-parent`，且默认不挂 workspace。HTTP daemon 共享宿主网络
  以便浏览器访问回环，因此必须只绑 `127.0.0.1`。pidfile/日志权限 600，socket 仅在 `/sbxhome` 内。
  如需彻底断网，请停止 daemon 后用 `--no-daemon --no-net` 前台运行。
- **非官方项目**：本项目独立开发，与 Qoder、Claude Code、CodeBuddy 的厂商无关联、
  未获背书。所有商标归各自所有者，名称仅作描述用途，详见 `NOTICE`。
  按 Apache-2.0 提供，不作任何担保。
- userns 检测读取 `kernel.unprivileged_userns_clone` 与 `user.max_user_namespaces`；
  若发行版两者都不提供，则交给 bwrap 自行尝试并报错。

## 排错

- `bwrap: Can't find source path /path/to/file`：被绑定源不存在；白名单中不存在的 home 路径会自动落 overlay，无需手动创建。
- 嵌套沙箱中 overlay 可能不可写，脚本会警告；用 `SBX_HOME_OVERRIDE` 或 `--state-dir` 指定可写位置。
- 某 CLI 按绝对路径 `/home/<user>/some/file` 写文件：真实 home 不可见，属隐私设计；用 `-r` 或 `--state-dir`。
- 需要读取真实 home 中的个别文件（`~/.npmrc`、`~/.gitconfig` 等）：
  `--show ~/.npmrc` 只读放行，或 `-r` 读写绑定。
- `--install` 失败：确认未加 `--no-net`，且 `/usr/bin/curl`、`npm` 存在。

## 贡献与许可

新增 wrapper 的 `SBX_*` 变量契约见 [CONTRIBUTING.md](CONTRIBUTING.md)。
本项目按 Apache-2.0 许可，详见 [LICENSE](LICENSE) 与 [NOTICE](NOTICE)。
