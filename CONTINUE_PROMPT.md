# 交接 Prompt — cli-sbx 项目继续工作

> 这个文件是给「接手本项目的 AI agent」的完整指令。它自包含：你不需要看任何历史对话，读本文件 + 仓库代码即可继续。
> 项目地址：https://github.com/Aer-Light-Work/cli-code-agent-bwrap

---

## 0. 你的角色与任务

你是接手 `cli-sbx` 项目的 AI agent。当前**唯一待办**是实现一个便利脚本 `add-model.sh`（设计已定稿，见第 5 节），然后验证、提交、推送、盯 CI。项目其余部分已完成且稳定，**不要改动无关代码**。

用简体中文沟通。

---

## 1. 项目背景

`cli-sbx` 用 bubblewrap (bwrap) 把 AI 编码 CLI 包在最小权限沙盒里运行，保留登录态/状态/自更新。公开发布在 GitHub，Apache-2.0，版权行 `Copyright 2026 Lagrange <Aer_shou@outlook.com>`。

### 架构（务必先读代码理解）
- `sbx-lib.sh`（核心库，`sbx_run()` + `sbx_build_bwrap_args()` + daemon 运行时）：flag 解析、bwrap 参数装配、`--clearenv` + env 白名单、`/sbxhome` 持久 overlay、遮蔽敏感目录、`SBX_INSTALL_ARGV` 数组安装、`--state-dir` 隔离、daemon（`SBX_DAEMON_SUPPORT/CMD/SOCKET/PORT/READY/ENV`）。**核心库已厂商无关化**（`*_BIN` override 用 `${SBX_NAME^^}_BIN` 参数化，API key 白名单移入各 profile 的 `SBX_ENV`）。
- `profiles/<name>.sh`：只含 `SBX_*` 赋值/条件逻辑的 bash 片段，被 `sbx.sh` source。**新增 CLI = 加一个 profile 文件**。
- `sbx.sh <name> [flags...]`：通用分发（source profile → source sbx-lib → sbx_run）；`--list` 列 profiles；`sbx daemon <start|stop|status|restart|list|stop --all>` 子命令；`claudecode` 是 claude 别名。
- 三个旧 wrapper（`claude-sbx.sh`/`codebuddy-sbx.sh`/`qoder-sbx.sh`）是 exec shim，保留向后兼容。
- `install.sh`（`SCRIPTS`/`PROFILES` 数组）、`Makefile`（install/uninstall/test/lint）、`tests/test_core.bats`（30 用例）、`.github/workflows/ci.yml`、`README.md` + `README.zh-CN.md`、`NOTICE`、`LICENSE`、`examples/`。

### 20 个 profile
claude, codebuddy, qoder, pi, opencode, qoder-intl, kimi-code, zcode, gemini, dsh（DeepSeek Harness WebUI daemon）, omp（Oh My Pi）, codex, aider, goose, amp, copilot, kiro, vibe, grok, mimo。

---

## 2. 当前状态（已验证）

- 分支 `main`，HEAD = `adfc852`，与 `origin/main` 同步，工作区干净。
- 30/30 bats 测试通过；`bash -n` 全过；CI 全绿。
- `./sbx.sh --list` 输出 20 个；`./sbx.sh daemon list` 仅输出 `dsh`。

---

## 3. 环境信息（关键，照抄即可）

- **网络代理**：本机可用代理 `http://127.0.0.1:32080`（`8080` 常无监听）。所有 git/gh/curl 网络命令加前缀：
  `HTTPS_PROXY=http://127.0.0.1:32080 HTTP_PROXY=http://127.0.0.1:32080 <命令>`
- **git/gh**：`gh` 已登录（账号 `LagrangeWithLight`，token 含 `workflow` scope），git 凭据助手已配置，无需重新登录。
- **提交身份**：用 `git -c user.name="Lagrange" -c user.email="Aer_shou@outlook.com" commit ...`，不要改 git 全局配置。
- **代理变量已内置透传**：`sbx-lib.sh:318-320` 的 keep 列表含 `http_proxy/https_proxy/no_proxy` 及大写形式，`--clearenv` 后用 `--setenv` 重新注入。宿主 export 代理即可在沙箱内 npm/curl 生效。
- **本机无 shellcheck / bats**（离线装不了），CI 环境有。本地用 `./tests/run.sh`（内置兼容 runner）跑测试。
- 提交后盯 CI：`gh run list --limit 2`、`gh run view <id>`，失败读 `--log-failed` 修复重推，直到全绿。不要 force push，不输出 token 值。

---

## 4. 已完成工作（不要重复/回退）

1. 公开发布初始化：Apache-2.0 LICENSE + NOTICE + .gitignore + 双语 README + install.sh + Makefile + tests + CI。
2. 修 CI 若干次（shellcheck 假阳性、checkout@v5、claude 改用 npm 安装 + `--allow-scripts` 解决 npm 12 allowScripts 拦截 postinstall 导致 native 二进制缺失）。
3. qoder 删除 `/qoderbin` 环境特定路径 + 增加 `--install`。
4. 合并 ref 旧版：claude 增加 `SBX_NPM_REGISTRY` + registry 校验；双语 README 补 `-e npm_config_registry` 技巧。
5. 五阶段扩展（见 git log `0568c04`→`adfc852`）：profile 数据层 + 核心库参数化、20 个 CLI、daemon 机制（默认开、`--no-daemon`/`SBX_DAEMON=0` 可关）。
6. 代理变量透传机制已确认可用（dry-run + 隔离 npm 实测）。

---

## 5. 待实现：`add-model.sh`（设计已定稿）

### 5.1 目标
给「无法用内置命令添加自定义模型」的 harness（codebuddy / omp / pi）提供统一命令行入口，屏蔽三者配置格式差异。**这是独立工具，不侵入 sbx-lib.sh 或各 profile。**

### 5.2 调研结论（已核实，直接用，不要重新研究）

| 项目 | CodeBuddy | Pi | Oh My Pi (omp) |
|---|---|---|---|
| 配置文件 | `~/.codebuddy/models.json` | `~/.pi/agent/models.json` | `~/.omp/agent/models.yml` |
| 格式 | JSON | JSON | **YAML** |
| 顶层结构 | `models` 数组 | `providers` 对象 | `providers` 对象 |
| URL 字段 | `url`（完整 `/chat/completions`） | `baseUrl`（根地址） | `baseUrl`（根地址） |
| apiKey 环境变量写法 | `"${VAR}"` | `"$VAR"`（**带 $**） | `VAR`（**不带 $**） |
| 内置添加命令 | 无（`/model` 只切换） | 无 | 无 |

**CodeBuddy**（官方 codebuddy.cn/docs/cli/models）：
```json
{"models":[{"id":"deepseek-chat","name":"DeepSeek V3","vendor":"DeepSeek","apiKey":"${DEEPSEEK_API_KEY}","url":"https://api.deepseek.com/v1/chat/completions","contextWindow":65536,"maxTokens":8192,"supportsToolCall":true}],"availableModels":["deepseek-chat"]}
```
`id` 唯一必填；按 id 合并（相同覆盖、不同追加）；`availableModels` 追加 id；支持热重载。

**Pi**（官方 pi.dev）：
```json
{"providers":{"deepseek":{"baseUrl":"https://api.deepseek.com/v1","api":"openai-completions","apiKey":"$DEEPSEEK_API_KEY","authHeader":true,"models":[{"id":"deepseek-chat","name":"DeepSeek V3","contextWindow":65536,"maxTokens":8192}]}}}
```

**omp**（官方中文翻译 wxyhgk/oh-my-pi-zh）：
```yaml
providers:
  deepseek:
    baseUrl: https://api.deepseek.com/v1
    api: openai-completions
    apiKey: DEEPSEEK_API_KEY   # 不带 $
    authHeader: true
    models:
      - id: deepseek-chat
        name: DeepSeek V3
        contextWindow: 65536
        maxTokens: 8192
```
omp 写后需重启或 `omp models refresh`；Pi 重开 `/model` 即生效。

### 5.3 已确认设计决策
- 形态：**参数式为主 + 交互回退**（参数不全用 `read -p` 追问）
- 范围：**codebuddy / pi / omp 三个 + 可扩展模板模式**
- 位置：**仓库根目录独立脚本 `add-model.sh`** + 双语 README 用法章节

### 5.4 CLI 接口
```
add-model.sh <harness> <provider-id> <model-id> [选项]
harness: codebuddy | pi | omp | template
选项：
  --name "显示名"           默认 model-id
  --url <base-url>          codebuddy 下自动补 /chat/completions
  --key-env <ENV_VAR>       环境变量名（按 harness 自动转 $VAR / ${VAR} / VAR 写法）
  --key-literal <value>     明文 key（不推荐，提示 chmod 600）
  --api <type>              默认 openai-completions
  --context-window <n>      默认 128000
  --max-tokens <n>          默认 16384
  --vendor <name>           仅 codebuddy
  --auth none               无认证（本地 Ollama 等）
  --dry-run                 只打印不落盘
  --force                   覆盖已存在同 id（默认拒绝）
退出码：参数错误 2、依赖缺失 127、已存在冲突 3、成功 0
--key-env 与 --key-literal 互斥
```

### 5.5 写入逻辑
- **codebuddy** → `~/.codebuddy/models.json`：url 补 `/chat/completions`；key-env → `"${FOO}"`；按 id 在 `models[]` upsert；`availableModels` 追加 id
- **pi** → `~/.pi/agent/models.json`：key-env → `"$FOO"`；`providers.<id>` 不存在则建（含 api/baseUrl/apiKey/authHeader/models[]），存在则在 models[] 按 id upsert
- **omp** → `~/.omp/agent/models.yml`：key-env → `FOO`（无 $）；同 pi 但生成 YAML；`authHeader: true`
- **template** → 用户给 `--config-file <path>` + `--format json|yaml` + 模板片段文件，只做「按 id 合并片段进数组/对象」，不做格式转换

### 5.6 幂等合并
- 读现有文件（不存在则建）；按 provider-id/model-id 定位
- 已存在同 id 且无 `--force` → exit 3；有 `--force` → 替换；不存在 → 追加
- 不改动无关配置
- JSON 用 `python3` 标准库 `json` 读写（保留缩进）；YAML 优先 `python3 -c 'import yaml'`，不可用则用内置简化生成器（仅生成受控 provider 块，避免 PyYAML 硬依赖）
- 写入前 `mkdir -p`；敏感文件 `chmod 600`

### 5.7 待实现文件清单
| 操作 | 文件 |
|---|---|
| 新增 | `add-model.sh`、`tests/test_add_model.bats` |
| 修改 | `README.md`、`README.zh-CN.md`、`install.sh`（SCRIPTS 加 add-model.sh）、`Makefile`（lint/test 纳入）、CI workflow（bash -n/shellcheck/bats 纳入新文件） |
| 不改 | `sbx-lib.sh`、各 profile |

### 5.8 测试计划
`tests/test_add_model.bats` 在临时 HOME 下运行（不碰真实状态目录）：
- codebuddy：JSON 结构正确、apiKey 为 `${FOO}`、url 补全 `/chat/completions`
- pi：apiKey 为 `$FOO`
- omp：apiKey 为 `FOO`（无 $）
- 幂等：重复加同 id 无 --force → exit 3；带 --force 成功
- 合并：保留已有 provider/model
- `--dry-run` 不落盘；`--key-env`/`--key-literal` 互斥校验

### 5.9 文档（双语）
README 加「Adding custom models」节：为什么需要、三格式对照表、每个 harness 一个完整示例、`--key-env` 配合 `export` 用法、沙盒说明（这些目录已被 SBX_RW 绑定，宿主/沙盒内运行写入同一位置）、template 用法。

---

## 6. 执行步骤（接手后按此做）

1. 读本文件 + `sbx-lib.sh`、`sbx.sh`、`profiles/codebuddy.sh`、`profiles/pi.sh`、`profiles/omp.sh`、README、`tests/test_core.bats`，确认理解。
2. 按 5.7 清单实现 `add-model.sh` + 测试 + 文档 + install/Makefile/CI 更新。
3. 验证：`bash -n` 全部；`./tests/run.sh` 全绿；手工跑几个示例（临时 HOME）确认三种格式输出正确、幂等与 --dry-run 行为正确。
4. 提交：`git add -A` → `git -c user.name="Lagrange" -c user.email="Aer_shou@outlook.com" commit -m "Add add-model.sh helper for custom models"` → `git push origin main`（经 32080 代理）。
5. 盯 CI 到全绿；汇报 commit hash、CI run ID、改动文件、验证结果。

---

## 7. 重要约束
- 只实现第 5 节的设计，不改无关代码、不回退已完成改进。
- 不 force push、不改 git 全局配置、不输出 token 值。
- 保持现有 30 用例与所有 profile 行为不变。
- 全程简体中文汇报。
