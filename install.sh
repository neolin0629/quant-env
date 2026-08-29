#!/usr/bin/env bash
#===============================================================================
# quant-env 安装 —— Debian 优先，兼容 macOS
#
#   Debian/Ubuntu : apt 装系统库 + GitHub Release 预编译二进制装 CLI 工具
#                   （不用 Linuxbrew：Debian 上大量 formula 无 bottle，会源码编译）
#   macOS         : Homebrew（Intel / Apple Silicon 由 brew 自行处理）
#
# 用法:
#   bash install.sh                  # 装软件 + 铺配置
#   bash install.sh --no-deploy      # 只装软件，不铺配置
#   GH_PROXY="" bash install.sh      # 关掉 GitHub 代理（海外机器）
#   SKIP_NODE=1 bash install.sh      # 不装 Node
#
# 幂等：重复运行安全，已安装的会跳过。
#===============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT/lib.sh"

DEPLOY=1
for a in "$@"; do
    case "$a" in
        --no-deploy) DEPLOY=0 ;;
        -h|--help) sed -n '2,17p' "$0"; exit 0 ;;
        *) warn "未知参数: $a" ;;
    esac
done

mkdir -p "$BIN_DIR"
export PATH="$BIN_DIR:$HOME/.local/node/bin:$PATH"

info "平台: ${PLATFORM} / $(uname -m)    二进制目录: ${BIN_DIR}"
[[ -n "$GH_PROXY" ]] && info "GitHub 代理: ${GH_PROXY}（设 GH_PROXY=\"\" 直连）" \
                     || info "GitHub 直连模式"

#===============================================================================
# 1. 系统层
#===============================================================================
if [[ "$PLATFORM" == "linux" ]]; then
    section "apt 基础包"

    APT_PKGS=(
        # shell 与基础
        zsh git curl wget ca-certificates tar unzip xz-utils file locales
        zsh-autosuggestions zsh-syntax-highlighting
        # 编译环境（少数 Python 包没有 wheel 时需要）
        build-essential pkg-config
        # 命令行工具（Debian 仓库版本够用，省掉一次下载）
        jq ripgrep fd-find bat git-delta less
        # 数据库客户端：PostgreSQL 主库 + Redis 实时层
        postgresql-client redis-tools
    )

    sudo apt-get update
    for p in "${APT_PKGS[@]}"; do
        dpkg -s "$p" &>/dev/null && continue
        sudo apt-get install -y --no-install-recommends "$p" || warn "apt: $p 安装失败"
    done

    # Debian 的 fd / bat 二进制改了名，补软链
    have fdfind && [[ ! -e "$BIN_DIR/fd"  ]] && ln -sf "$(command -v fdfind)" "$BIN_DIR/fd"
    have batcat && [[ ! -e "$BIN_DIR/bat" ]] && ln -sf "$(command -v batcat)" "$BIN_DIR/bat"

    # apt 里没有 / 版本过旧时的兜底
    have rg    || gh_install rg    BurntSushi/ripgrep "ripgrep-{ver}-${ARCH_MUSL}.tar.gz"
    have fd    || gh_install fd    sharkdp/fd         "fd-{tag}-${ARCH_MUSL}.tar.gz"
    have bat   || gh_install bat   sharkdp/bat        "bat-{tag}-${ARCH_MUSL}.tar.gz"
    have delta || gh_install delta dandavison/delta   "delta-{tag}-${ARCH_RUST}.tar.gz"

    # 默认 shell 切 zsh。显式优先 /usr/bin/zsh：
    # 机器上若装过 Linuxbrew，command -v zsh 可能指向 brew 的 zsh，
    # 而本方案不依赖 Homebrew，登录 shell 挂在 brew 上等于多一层无谓耦合。
    ZSH_BIN="/usr/bin/zsh"
    [[ -x "$ZSH_BIN" ]] || ZSH_BIN="$(command -v zsh || true)"
    if [[ -n "$ZSH_BIN" && "${SHELL:-}" != "$ZSH_BIN" ]]; then
        grep -qxF "$ZSH_BIN" /etc/shells 2>/dev/null || \
            echo "$ZSH_BIN" | sudo tee -a /etc/shells >/dev/null
        sudo chsh -s "$ZSH_BIN" "$USER" && \
            success "默认 shell → ${ZSH_BIN}（重新登录生效）" || \
            warn "chsh 失败，可手动执行: sudo chsh -s $ZSH_BIN $USER"
    else
        info "默认 shell 已是 ${SHELL:-未知}"
    fi
else
    section "Homebrew"
    if ! have brew; then
        error "未检测到 Homebrew，请先安装:"
        echo '  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"'
        exit 1
    fi
    export HOMEBREW_API_DOMAIN="https://mirrors.tuna.tsinghua.edu.cn/homebrew-bottles/api"
    export HOMEBREW_BOTTLE_DOMAIN="https://mirrors.tuna.tsinghua.edu.cn/homebrew-bottles"
    brew update
fi

#===============================================================================
# 2. CLI 工具
#===============================================================================
section "CLI 工具"

if [[ "$PLATFORM" == "linux" ]]; then
    gh_install eza      eza-community/eza        "eza_${ARCH_RUST}.tar.gz"
    gh_install zoxide   ajeetdsouza/zoxide       "zoxide-{ver}-${ARCH_MUSL}.tar.gz"
    gh_install fzf      junegunn/fzf             "fzf-{ver}-linux_${ARCH_DEB}.tar.gz"
    gh_install starship starship/starship        "starship-${ARCH_RUST}.tar.gz"
    gh_install zellij   zellij-org/zellij        "zellij-${ARCH_MUSL}.tar.gz"
    gh_install btm      ClementTsang/bottom      "bottom_${ARCH_RUST}.tar.gz"
    gh_install lazygit  jesseduffield/lazygit    "lazygit_{ver}_linux_${ARCH_GO}.tar.gz"
    gh_install glow     charmbracelet/glow       "glow_{ver}_Linux_${ARCH_GO}.tar.gz"
    gh_install duckdb   duckdb/duckdb            "duckdb_cli-linux-${ARCH_DEB}.zip"
    gh_install yazi     sxyazi/yazi              "yazi-${ARCH_RUST}.zip" yazi ya

    # Neovim 需要整棵 runtime 目录，直接铺进 ~/.local（标准 prefix 布局）
    if ! have nvim; then
        info "安装 neovim ..."
        NVIM_OK=0
        for a in "nvim-linux-${ARCH_NVIM}.tar.gz" "nvim-linux64.tar.gz"; do
            if curl -fsSL -m 300 "$(ghurl "https://github.com/neovim/neovim/releases/latest/download/${a}")" \
               | tar xz -C "$HOME/.local" --strip-components=1 2>/dev/null; then
                NVIM_OK=1; break
            fi
        done
        (( NVIM_OK )) && success "neovim 已安装 → ~/.local/bin/nvim" || note_fail "neovim"
    else
        info "nvim 已安装，跳过"
    fi
else
    BREW_FORMULAE=(
        fzf fd ripgrep eza zoxide bat glow jq
        starship zellij bottom
        yazi sevenzip
        neovim lazygit git-delta duckdb
        zsh-autosuggestions zsh-syntax-highlighting
        # 数据库客户端，对齐 Linux 侧的 postgresql-client / redis-tools。
        # libpq 是 keg-only（不进 PATH），psql / pg_dump 藏在它的 bin 里，
        # 由 config/zsh/config.zsh 探测 $HOMEBREW_PREFIX/opt/libpq/bin 后补进 PATH。
        # 装 redis 是为了 redis-cli；brew 没有单独的 redis-tools 包。
        libpq redis
    )
    for p in "${BREW_FORMULAE[@]}"; do
        brew list "$p" &>/dev/null && { info "$p 已安装，跳过"; continue; }
        brew install "$p" || note_fail "$p"
    done

    for c in ghostty zed font-fira-code-nerd-font font-symbols-only-nerd-font; do
        brew list --cask "$c" &>/dev/null && { info "$c 已安装，跳过"; continue; }
        # 手动装过的 app 不在 brew 管理下，直接 install --cask 会因「App 已存在」失败
        case "$c" in
            ghostty) [[ -d /Applications/Ghostty.app ]] && \
                { info "Ghostty.app 已手动安装，跳过 cask"; continue; } ;;
            zed)     [[ -d /Applications/Zed.app ]] && \
                { info "Zed.app 已手动安装，跳过 cask"; continue; } ;;
        esac
        brew install --cask "$c" || note_fail "$c"
    done
fi

#===============================================================================
# 3. Python: uv（唯一的 Python 入口）
#===============================================================================
section "Python (uv)"

if have uv; then
    info "uv 已安装: $(uv --version)"
elif [[ "$PLATFORM" == "linux" ]]; then
    gh_install uv astral-sh/uv "uv-${ARCH_RUST}.tar.gz" uv uvx
else
    brew install uv || note_fail "uv"
fi

if have uv; then
    # ruff: 检查/格式化；pgcli: 带补全的 psql 替代。已由别的方式装过就跳过。
    for t in ruff pgcli; do
        have "$t" && { info "$t 已安装，跳过"; continue; }
        uv tool install "$t" || warn "uv tool install $t 失败"
    done
fi

#===============================================================================
# 4. Node.js
#    不用 nvm：实测 nvm.sh 每开一个 shell 要 1180ms，而这台机器根本不需要
#    在多个 Node 版本之间切换。
#    装完在 macOS 上 pin 住，避免 brew upgrade 静默跳大版本。
#===============================================================================
if [[ -z "${SKIP_NODE:-}" ]]; then
    section "Node.js"
    NODE_MIRROR="${NODE_MIRROR:-https://npmmirror.com/mirrors/node}"

    if have node; then
        info "node 已安装: $(node -v)  ($(command -v node))"
    elif [[ "$PLATFORM" == "macos" ]]; then
        # brew 的 node formula 跟随最新大版本。不想被 `brew upgrade` 静默抬过
        # 大版本，用 `brew pin node` 锁住升级时机；不建议改钉 node@N（keg-only，
        # 且容易钉在一条即将进入维护期的旧线上）。当前 LTS 线查 nodejs.org/en/about/previous-releases
        brew install node || note_fail "node"
    else
        NODE_VER="${NODE_VER:-}"
        if [[ -z "$NODE_VER" ]] && have jq; then
            NODE_VER="$(curl -fsSL -m 30 "${NODE_MIRROR}/index.json" 2>/dev/null \
                        | jq -r 'map(select(.lts != false))[0].version' 2>/dev/null || true)"
        fi
        if [[ -z "$NODE_VER" || "$NODE_VER" == "null" ]]; then
            note_fail "node（无法解析 LTS 版本号，可用 NODE_VER=v22.x.x 手动指定）"
        else
            info "安装 Node ${NODE_VER} → ~/.local/node"
            mkdir -p "$HOME/.local/node"
            if curl -fsSL -m 600 "${NODE_MIRROR}/${NODE_VER}/node-${NODE_VER}-linux-${ARCH_NODE}.tar.xz" \
               | tar xJ -C "$HOME/.local/node" --strip-components=1; then
                success "Node ${NODE_VER} 已安装"
            else
                note_fail "node"
            fi
        fi
    fi

    # macOS: 锁住升级时机。brew upgrade 会跳过 pinned formula。
    # 防的不是「新版本不好」，是「你为了升别的东西跑一次 brew upgrade，
    # Node 被顺手抬过一个大版本，全局包一夜坏掉而你想不到原因」。
    # 要主动升级见 AGENTS.md §3「有意升级 Node」。
    if [[ "$PLATFORM" == "macos" ]] && brew list node &>/dev/null; then
        if brew list --pinned 2>/dev/null | grep -qx node; then
            info "node 已 pin，brew upgrade 会跳过它"
        else
            brew pin node && success "node 已 pin（$(node -v)）" || warn "brew pin node 失败"
        fi
    fi
    # Linux 侧不需要 pin：node 是解到 ~/.local/node 的 tarball，本来就不会自动升级。

    if have npm; then
        npm config set registry https://registry.npmmirror.com || true
        info "npm registry → registry.npmmirror.com"
    fi
fi

#===============================================================================
# 5. bat 主题
#    Catppuccin 不是 bat 内置主题，不装的话 bat 会报 unknown theme。
#    delta 也复用 bat 的主题库，所以这一步同时管住了 git diff 的配色。
#===============================================================================
section "bat 主题"
BAT_THEME_FILE="$HOME/.config/bat/themes/Catppuccin Macchiato.tmTheme"
if have bat && [[ ! -f "$BAT_THEME_FILE" ]]; then
    mkdir -p "$(dirname "$BAT_THEME_FILE")"
    if curl -fsSL -m 60 -o "$BAT_THEME_FILE" \
       "$(ghurl 'https://github.com/catppuccin/bat/raw/main/themes/Catppuccin%20Macchiato.tmTheme')"; then
        bat cache --build >/dev/null 2>&1 && success "bat 主题已安装" || warn "bat cache --build 失败"
    else
        rm -f "$BAT_THEME_FILE"
        warn "bat 主题下载失败，将回退到 bat 默认主题"
    fi
else
    info "bat 主题已就绪或 bat 不可用，跳过"
fi

#===============================================================================
# 6. yazi 插件（parquet / csv 直接预览，量化场景的核心价值）
#===============================================================================
section "yazi 插件"
if have ya; then
    # ya 内部走 git clone github，临时挂上代理
    [[ -n "$GH_PROXY" ]] && \
        git config --global url."${GH_PROXY}/https://github.com/".insteadOf "https://github.com/"

    # ya pack 已在 yazi 25.x 移除，只保留 ya pkg add
    ya_add() { ya pkg add "$1" 2>/dev/null || warn "yazi 插件 $1 安装失败"; }
    ya_add wylie102/duckdb                    # 仓库实名 duckdb.yazi，ya 会自动补后缀
    ya_add yazi-rs/plugins:piper              # Reledia/glow 已弃用，改用 piper 继续预览 .md
    ya_add yazi-rs/plugins:git
    ya_add yazi-rs/flavors:catppuccin-macchiato

    [[ -n "$GH_PROXY" ]] && \
        git config --global --unset url."${GH_PROXY}/https://github.com/".insteadOf 2>/dev/null || true
    success "yazi 插件处理完成"
else
    warn "ya 不可用，跳过 yazi 插件"
fi

#===============================================================================
# 7. 铺配置
#===============================================================================
if (( DEPLOY )); then
    bash "$ROOT/deploy.sh"
else
    info "--no-deploy：跳过配置铺设，需要时执行 bash deploy.sh"
fi

#===============================================================================
# 8. 结果核对
#===============================================================================
section "安装结果"
for c in zsh git nvim fzf fd rg bat eza zoxide starship zellij btm lazygit delta \
         duckdb glow jq yazi uv ruff pgcli node npm psql redis-cli; do
    if have "$c"; then
        printf "  ${GREEN}✓${NC} %-10s %s\n" "$c" "$(command -v "$c")"
    else
        printf "  ${YELLOW}−${NC} %-10s %s\n" "$c" "未安装"
    fi
done

report_failures

cat <<EOF

$(echo -e "${YELLOW}下一步:${NC}")
  1. exec zsh          # 或重新登录（Linux 首次装 zsh 时需要重新登录）
  2. zq                # 打开量化工作区

$(echo -e "${YELLOW}说明:${NC}")
  · 二进制装在 ${BIN_DIR}，Node 在 ~/.local/node，都不需要 sudo
  · Nerd Font 要装在**你本地终端所在的机器**上，不是这台被 SSH 的机器
    下载: https://www.nerdfonts.com/font-downloads （FiraCode Nerd Font）
  · 改配置直接编辑 ${ROOT}/config/ 下的文件，软链即刻生效
EOF
