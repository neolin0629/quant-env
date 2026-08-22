# quant-env

量化研究的命令行环境。Debian 优先，兼容 macOS（Intel / Apple Silicon）。

## 用法

```bash
git clone <repo> ~/quant-env && cd ~/quant-env
bash install.sh            # 装软件 + 铺配置
```

| 命令 | 作用 |
|---|---|
| `bash install.sh` | 装软件 + 铺配置 |
| `bash install.sh --no-deploy` | 只装软件 |
| `bash deploy.sh` | 只铺配置（软链 `config/` → `~`） |
| `bash deploy.sh --dry-run` | 预览会改哪些文件 |
| `bash deploy.sh --copy` | 复制而不是软链 |

常用环境变量：`GH_PROXY=""` 关代理、`AGENT_CLI=""` 不装 agent CLI、`SKIP_NODE=1` 不装 Node。

## 结构

```
lib.sh       日志 / 平台架构探测 / GitHub Release 安装器
install.sh   装软件
deploy.sh    铺配置：config/ 软链到 ~，备份原文件
config/      真实配置文件，直接编辑即刻生效（软链模式）
```

`~/.zshrc` 里只有一个托管块，指向 `~/.config/zsh/config.zsh`。
**个人定制写 `~/.config/zsh/local.zsh`，脚本永不覆盖它。**

## 关键选择

**Linux 不用 Homebrew。** Debian 上大量 formula 没有 Linux bottle，会退化成源码编译，还会拖进一整套 brew 自带的 gcc/glibc。改成 apt 装系统库 + GitHub Release 预编译二进制装 CLI 工具，装机几分钟，全部落在 `~/.local/bin`，不需要 sudo。

**不用 nvm。** 实测 `nvm.sh` 每开一个 shell 要 1180ms。Node 在这里只是 agent CLI 和 npm 包的运行时，不需要多版本切换，所以直接铺一份 LTS 到 `~/.local/node`，启动开销归零。

**Neovim 极简无插件。** 看代码用 Zed，nvim 只负责在终端里改配置文件。一个 70 行的 `init.lua`，零网络依赖、零启动等待。要加插件时再引入 lazy.nvim 不迟。

**Node 固定一份，不做版本切换。** Linux 从官方 dist 里挑当前 LTS 解到 `~/.local/node`，
本来就不会自动升级；macOS 用 `brew install node` 并 `brew pin node`（install.sh 自动做）。

要防的不是「新版本不好」，是**无人值守的大版本跳跃**——原生扩展绑 Node ABI，`engines`
字段也会拒装，而你为了升别的东西跑一次 `brew upgrade` 就可能被顺手抬过一个大版本。
pin 锁的是**升级时机**；不要改钉 `node@N`（keg-only，且容易钉在一条即将进维护期的旧线上）。
主动升级的正确步骤见 `AGENTS.md` §3。

**Python 只走 uv。** `uv run` / `uv sync`；`ruff`、`pgcli` 用 `uv tool install`。

**zellij 键位搬到 Alt 系。** zellij 默认拿 `Ctrl+n/p/b/t/h/o` 当模式前缀，这几个键在 readline 和 agent CLI 里天天用（翻历史、菜单上下选、光标左移、fzf 找文件）。功能一个没少，只是入口换成 `Alt+w/t/r/m/d`。想回官方默认就删掉 `config/zellij/config.kdl` 里的 `keybinds` 块。

**主题统一 Catppuccin Macchiato。** starship / bat / delta / lazygit / zellij / yazi。例外是 nvim，用内置的 habamax——catppuccin 的 nvim 配色需要插件。

## 速查

| 命令 | 作用 |
|---|---|
| `zq` | 量化工作区（zellij：agent / run / shell + 系统监控标签） |
| `yy` | yazi 浏览文件，退出后自动 cd 过去 |
| `pqs` / `pqh` / `pqn` | parquet 看 schema / 前 N 行 / 行数 |
| `csvh` | csv 前 N 行 |
| `dsql "<SQL>"` | 跑一条 DuckDB SQL |
| `fe` / `rgf` | fzf 选文件 / ripgrep 搜内容后跳到命中行 |
| `clipcopy` | 复制到剪贴板，SSH 下自动走 OSC52 |

zellij：`Alt+n` 新面板、`Alt+hjkl` 切焦点、`Alt+w` 面板模式、`Alt+t` 标签模式、
`Ctrl+g` 锁定（放行所有按键，跑全屏 TUI 时用）、`Ctrl+q` 退出。

macOS 上需要在终端里开 `macos-option-as-alt`，否则 Option 发不出 Alt。
