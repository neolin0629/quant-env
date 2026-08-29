# AGENTS.md —— quant-env 部署与维护指引

给在其他机器上执行部署/迁移的 agent 看。人类读 `README.md` 即可。

本文用词：**必须 / 禁止 / 建议**。凡标「必须」的步骤不要跳过或改写顺序。

---

## 0. 这个仓库是什么

量化研究的命令行环境。两条铁律：

1. **配置正文是 `config/` 下的真实文件，不是脚本里的 heredoc。** 改配置就直接改那些文件。
2. **`~` 下的配置是指向 `config/` 的软链。** 所以改完立即生效，不需要重跑脚本。

```
lib.sh       日志 / 平台架构探测 / GitHub Release 安装器（被另两个脚本 source）
install.sh   装软件
deploy.sh    铺配置：config/ 软链到 ~，替换前自动备份
config/      真实配置文件
```

### 不变量（禁止破坏）

| 禁止 | 原因 |
|---|---|
| 把配置正文塞回脚本的 heredoc | 会重新引入转义 bug，且 Zed 里失去语法高亮 |
| 在 Linux 上引入 Homebrew/Linuxbrew | Debian 上大量 formula 无 bottle，会退化成源码编译 |
| 引入 nvm / pyenv / rbenv 之类的 shell 版本管理器 | 实测 nvm.sh 每开一个 shell 要 1039ms |
| 修改或覆盖 `~/.config/zsh/local.zsh` | 那是机器专属定制，用户自己维护 |
| 往 `~/.zshrc` 里加托管块以外的东西 | `.zshrc` 只允许有一个 quant-env 块 |
| 未经用户确认执行 `rm -rf` / `brew uninstall` / `apt remove` | 不可逆 |
| 手打/复述含 Nerd Font 私有区字形的配置（starship 分隔符、图标） | 字形会在转述中丢失，见 §7 |
| 在 macOS 上 unpin 了 node 却不装回去 | `brew upgrade` 会静默跳大版本，见 §3 |

`~/.config/zsh/config.zsh` 是被管理的文件（软链）。要加通用配置就改 `config/zsh/config.zsh`；
只对当前机器成立的东西（私有路径、机器专属环境变量）一律写 `~/.config/zsh/local.zsh`。

---

## 1. 任务 A：全新机器安装

前提：Debian/Ubuntu 或 macOS；macOS 需先有 Homebrew。

```bash
git clone <repo> ~/quant-env && cd ~/quant-env
bash install.sh
```

国内机器默认走 `GH_PROXY=https://ghfast.top`。海外机器用 `GH_PROXY="" bash install.sh`。

install.sh 幂等，失败的条目会在末尾汇总，换个代理重跑即可。

装完**必须**执行验证清单（见 §4）。

---

## 2. 任务 B：从机器上既有的 zsh 配置迁移

这是最容易出事的场景。按顺序做。

### B1. 先完整读一遍 `~/.zshrc`（必须）

**禁止只用 grep 判断内容。** 实际案例：某次迁移用 grep 扫了 `nvm|brew|starship|source`，
漏掉了最后一行 `export PATH="/usr/local/opt/libpq/bin:$PATH"` —— 那是 keg-only 的 libpq，
是这台机器上 `psql` 的唯一来源，删掉就没有 psql 了。

同样**必须**完整读：`~/.zprofile`、`~/.zshenv`、`~/.profile`（如果存在）。

读完把内容分成三类：

| 类别 | 处置 |
|---|---|
| quant-env 已覆盖的（PATH、starship、fzf、zoxide、zsh 插件、Homebrew 镜像） | 删 |
| 通用但 quant-env 还没有的 | 加到 `config/zsh/config.zsh`，并说明为什么 |
| 只对这台机器成立的（私有路径、机器专属变量、版本管理器） | 移到 `~/.config/zsh/local.zsh` |

### B2. 备份（必须）

```bash
cp ~/.zshrc ~/.zshrc.before-quant-env
```

`deploy.sh` 自己也会给每个被替换的文件生成 `.bak.<时间戳>`，但 `.zshrc` 手工重写前**必须**再单独备份一次。

### B3. 铺配置

```bash
cd ~/quant-env
bash deploy.sh --dry-run    # 先看会动哪些文件
bash deploy.sh
```

`deploy.sh` 会自动清理带块标记的旧配置段，并对没有标记的裸行发出警告——
**那些裸行脚本不会动，必须由你手工处理**（它们是用户自己写的内容）。

### B4. 重写 `~/.zshrc`

目标状态就是这些：

```zsh
# >>> quant-env >>>
[[ -r "$HOME/.config/zsh/config.zsh" ]] && source "$HOME/.config/zsh/config.zsh"
# <<< quant-env <<<
```

### B5. 处理版本管理器（如果有）

先量再动。用 zprof 确认它到底占多少：

```bash
zsh -f -c 'zmodload zsh/zprof; source ~/.config/zsh/config.zsh; zprof | head -12'
```

如果要迁移（例如 nvm → 系统 node），**顺序必须是**：

1. 记录现有全局包：`npm ls -g --depth=0`
2. 装新运行时：`brew install node`（macOS）
3. **验证新运行时可用**：`/usr/local/bin/node -v`（或对应前缀）
4. 用新运行时重装全局包，逐个确认可执行文件已生成
5. 从 `local.zsh` 摘掉版本管理器的加载
6. **最后**才 `rm -rf ~/.nvm`

**禁止**在第 4 步验证通过之前删掉旧运行时——否则机器上会没有 node。

### B6. 清理旧配置残留

只清理确认已无人引用的。删除前**必须**向用户确认。常见项：

- `~/.local/share/nvim` + `~/.local/state/nvim` + `~/.config/nvim/lua` + `lazy-lock.json`
  （本方案的 nvim 是无插件配置，这些是旧插件管理器留下的，可再生）
- 只为旧 nvim LSP 装的 formula：`stylua`、`lua-language-server`

**禁止**擅自删 `ffmpeg` / `imagemagick` / `poppler` —— 用户可能直接在用，且 yazi 的内置
预览会用到（poppler → PDF，ffmpeg → 视频缩略图）。

---

## 3. 任务 C：日常更新

| 要改什么 | 改哪里 |
|---|---|
| shell 别名/函数/环境变量 | `config/zsh/config.zsh` |
| 提示符 | `config/starship.toml` |
| 终端复用器键位 | `config/zellij/config.kdl` |
| nvim | `config/nvim/init.lua` |
| 加/删一个 CLI 工具 | `install.sh` 的 `APT_PKGS` / `gh_install` 列表 / `BREW_FORMULAE` |
| 加/删/换一个 yazi 插件 | `install.sh` 的 yazi 插件段（`ya pkg add`）；预览器/抓取器映射在 `config/yazi/yazi.toml` |
| 只对当前机器成立的东西 | `~/.config/zsh/local.zsh`（**不进仓库**） |

软链模式下改 `config/` 立即生效，**不需要**重跑 `deploy.sh`。
只有新增/删除文件（改动了 `deploy.sh` 里的 `LINKS` 映射表）才需要重跑。

### 有意升级 Node（macOS）

`node` 是 pinned 的，`brew upgrade` 会跳过它。要主动升级**必须**按这个顺序：

```bash
brew list --pinned                        # 确认 node 在列
npm ls -g --depth=0 | tee /tmp/globals.txt # 先记下全局包
brew unpin node
brew upgrade node
node -v                                   # 确认新版本
npm ls -g --depth=0                       # 对照 /tmp/globals.txt
# 逐个验证 CLI 真的能跑，缺的重装: npm i -g <pkg>
brew pin node                             # 装回锁
```

跨大版本时**必须**逐个验证全局包仍可用。带原生扩展的包绑 Node 的 ABI
（`NODE_MODULE_VERSION`），大版本一变预编译二进制就失配，会退化成本地源码编译或直接装不上。

**禁止**跳过最后的 `brew pin node`。

### 判断当前该用哪条 Node 线

**禁止凭印象说「某版本是 LTS」。** 查官方 schedule：

```bash
curl -fsS https://ghfast.top/https://raw.githubusercontent.com/nodejs/Release/main/schedule.json \
 | python3 -c "
import json,sys,datetime
d=json.load(sys.stdin); today=datetime.date.today(); print('today',today)
for k,v in sorted(d.items(), key=lambda x:int(x[0][1:]) if x[0][1:].isdigit() else 0):
    if not k[1:].isdigit() or int(k[1:])<24: continue
    print(k, '进入LTS', v.get('lts','永不(奇数版)'), '维护期', v.get('maintenance','?'), 'EOL', v.get('end','?'))"
```

规则：奇数大版本**永不**进 LTS；偶数版在发布当年 10 月转 Active LTS。

**禁止**因为「要用 LTS」就去钉一个更老的 `node@N` —— 很可能那条线正要进维护期。
实例：2026-08 时 v24 是 Active LTS、v26 是 Current，但两个月后（v24 于 2026-10-20 进维护期、
v26 于 2026-10-28 转 LTS）两者角色互换，且 v26 的 EOL 比 v24 晚整一年。
当时退回 `node@24` 就是往旧线上钉。

### 新增一个 GitHub Release 二进制

在 `install.sh` 加一行，模板里 `{tag}` = 完整 tag（如 `v1.2.3`），`{ver}` = 去掉 v（如 `1.2.3`）：

```bash
gh_install <检测用的命令名> <owner/repo> "<资源名模板>" [要提取的二进制名...]
```

**加之前必须先确认真实资源名**，不要凭印象写：

```bash
curl -fsS "https://api.github.com/repos/OWNER/REPO/releases/latest" \
  | python3 -c "import json,sys; d=json.load(sys.stdin); print(d['tag_name']); [print(a['name']) for a in d['assets']]"
```

已知易错点：lazygit 是小写 `linux_x86_64`，glow 是大写 `Linux_x86_64`；
duckdb 的 arm 包叫 `arm64` 不是 `aarch64`；bottom / ripgrep 的 tag 没有 `v` 前缀。

---

## 4. 验证清单（每次改动后必须跑）

```bash
# 1. 脚本语法
cd ~/quant-env && for f in lib.sh install.sh deploy.sh; do bash -n "$f" || echo "FAIL $f"; done

# 2. 生成的 zsh 配置语法
zsh -n config/zsh/config.zsh

# 3. 沙箱里跑一遍 deploy，不碰真实 HOME
rm -rf /tmp/qv && mkdir -p /tmp/qv && HOME=/tmp/qv bash deploy.sh >/dev/null 2>&1
find /tmp/qv -type l | wc -l          # 应为 13（Linux）/ 14（macOS，多一个 ghostty）

# 4. 配置能被真实加载，函数都在
HOME=/tmp/qv zsh -c 'source $HOME/.config/zsh/config.zsh; whence -w zq pqs pqh pqn csvh dsql fe rgf yy mkcd'

# 5. 幂等：重跑应该 0 个新备份
HOME=/tmp/qv bash deploy.sh 2>&1 | grep -c 备份    # 应为 0
rm -rf /tmp/qv

# 6. TOML 合法
python3 -c "
import tomllib,pathlib
for p in ['config/starship.toml','config/yazi/yazi.toml','config/yazi/keymap.toml','config/yazi/theme.toml']:
    tomllib.loads(pathlib.Path(p).read_text()); print('OK',p)"

# 7. zellij 配置合法（需要已装 zellij）
zellij --config config/zellij/config.kdl setup --check 2>&1 | grep -i "well defined\|error"

# 8. nvim 配置能起来
nvim --headless -c 'lua print("ok " .. vim.g.colors_name)' -c qa
```

迁移场景**额外必须**验证迁移前能用的东西现在还能用：

```bash
zsh -i -c 'for c in node npm psql git nvim starship uv duckdb; do printf "%-10s %s\n" "$c" "$(command -v $c || echo 缺失)"; done'
```

### 启动耗时

```bash
zsh -i -c exit >/dev/null 2>&1   # 预热 zcompdump
for i in 1 2 3; do /usr/bin/time -p zsh -i -c exit 2>&1 | awk '/^real/{printf "%.0f ms\n",$2*1000}'; done
```

健康范围 **100~250ms**。超过 500ms 就用 zprof 定位（见 B5）。
典型元凶：版本管理器、未缓存的 compinit（差 810ms）、`eval "$(brew shellenv)"`（70ms）。

---

## 5. 故障排查

| 现象 | 原因与处置 |
|---|---|
| `gh_install` 大面积失败 | GitHub 代理失效。换 `GH_PROXY=https://gh-proxy.com` 或 `https://ghproxy.net` 重跑 |
| 某个工具报「取不到版本号」 | tag 解析失败（redirect 和 API 都不通）。查真实资源名后改成不带占位符的模板 |
| apt 报某包不存在 | Debian 版本较老。用 `have <cmd> \|\| gh_install ...` 兜底 |
| Node 装不上，报无法解析 LTS | `NODE_VER=v24.x.x bash install.sh` 手动指定 |
| bat 报 unknown theme | 主题没装成。`install.sh` 的 bat 主题步骤失败了，重跑或删掉 `config.zsh` 里的 `BAT_THEME` |
| yazi 插件装不上 / `ya pack` 报子命令不存在 | yazi ≥25.x 已移除 `ya pack`，一律用 `ya pkg add`；`Reledia/glow` 已弃用，`.md` 预览改走 `yazi-rs/plugins:piper` |
| zsh 启动报 `can't change option: zle` | 只在非 tty（`zsh -i -c`）出现，是测量方式的产物，不是故障 |
| macOS 上 Alt 键位全失效 | 终端没开 `macos-option-as-alt`。Ghostty 配置里已设，其他终端要自己开 |
| Apple Silicon 上 `man` 查不到 brew 装的工具 | `config.zsh` 已补 MANPATH；若仍不行确认 `HOMEBREW_PREFIX` 探测正确 |

### 平台差异速查

| | Debian/Ubuntu | macOS |
|---|---|---|
| 包来源 | apt + GitHub Release 二进制 | Homebrew |
| 二进制位置 | `~/.local/bin` | `$HOMEBREW_PREFIX/bin` |
| Homebrew 前缀 | 不用 | Apple Silicon `/opt/homebrew`，Intel `/usr/local`（运行时探测） |
| Node | `~/.local/node` 解 tarball，天然不会自动升级 | `brew install node` + **`brew pin node`**（install.sh 自动做）。**禁止**改钉 `node@N` |
| zsh 插件 | `/usr/share/zsh-*/` | `$HOMEBREW_PREFIX/share/zsh-*/` |
| 剪贴板 | wl-copy / xclip / OSC52 | pbcopy |

架构差异只影响 Linux 的资源名（`lib.sh` 里的 `ARCH_*`）。macOS 上 brew 自己处理 Intel/ARM，
**唯一**需要区分的是 Homebrew 前缀，那在 `config/zsh/config.zsh` 里运行时探测。
**禁止**为了 Intel/Apple Silicon 拆分脚本。

---

## 7. 已知陷阱：Nerd Font 私有区字形

`config/starship.toml` 里有 47 个私有区（U+E000–U+F8FF 及补充私有区）字形：powerline 分隔符
`U+E0B6`（左圆角）/ `U+E0B0`（右三角）/ `U+E0B4`（右圆角），以及各语言和 OS 的图标。

**这些字形在"读出来再写回去"的过程中会被静默丢掉**，结果是分隔符变成空的 `[]`，
提示符还能用、颜色也对，只是圆角和图标没了——很难第一眼发现。

规则：

- **禁止**手打或复述这些字形。要改 starship 配置，只能用脚本对原文件做定点替换，
  或者从备份 `cp` 回来，让字节原样通过。
- 改完**必须**核对字形数量没少：

```bash
python3 -c "
import pathlib
t=pathlib.Path('config/starship.toml').read_text()
n=[c for c in t if 0xE000<=ord(c)<=0xF8FF or 0xF0000<=ord(c)]
print('Nerd Font 字形数:', len(n), '(基准 47)')
fmt=t.split('format = \"\"\"')[1].split('\"\"\"')[0]
print('分隔符:', sorted({hex(ord(c)) for c in fmt if ord(c)>0xE000}))"
```

预期输出包含 `['0xe0b0', '0xe0b4', '0xe0b6']`。

## 6. 汇报要求

改完必须向用户说明：

1. 改了哪些文件，每个文件为什么改
2. §4 验证清单跑了哪些、结果如何；**没跑的要明说没跑**
3. 有备份的，说清备份在哪
4. 涉及不可逆操作的，说清删了什么、能不能恢复
5. 迁移场景：迁移前后的启动耗时对比

**禁止**在没有实际执行验证命令的情况下声称验证通过。
