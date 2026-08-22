#!/usr/bin/env bash
#===============================================================================
# quant-env 配置铺设 —— 把 config/ 下的文件软链到 ~ 对应位置
#
# 用法:
#   bash deploy.sh              # 软链（已有文件先备份成 .bak.<时间戳>）
#   bash deploy.sh --dry-run    # 只看会改什么
#   bash deploy.sh --copy       # 复制而不是软链（不想依赖本目录长期存在时用）
#
# 软链模式下，直接编辑 config/ 里的文件即刻生效，不需要重跑本脚本。
# 个人定制写 ~/.config/zsh/local.zsh，该文件不受本脚本管理。
#===============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT/lib.sh"

DRY=0; COPY=0
for a in "$@"; do
    case "$a" in
        --dry-run) DRY=1 ;;
        --copy)    COPY=1 ;;
        -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
        *) warn "未知参数: $a" ;;
    esac
done
(( DRY )) && warn "dry-run 模式，不会改动任何文件"

#===============================================================================
# 映射表:  config/ 下的路径   →   $HOME 下的路径
#===============================================================================
LINKS=(
    "zsh/config.zsh             .config/zsh/config.zsh"
    "starship.toml              .config/starship.toml"
    "nvim/init.lua              .config/nvim/init.lua"
    "zellij/config.kdl          .config/zellij/config.kdl"
    "zellij/layouts/quant.kdl   .config/zellij/layouts/quant.kdl"
    "yazi/yazi.toml             .config/yazi/yazi.toml"
    "yazi/keymap.toml           .config/yazi/keymap.toml"
    "yazi/theme.toml            .config/yazi/theme.toml"
    "yazi/init.lua              .config/yazi/init.lua"
    "lazygit/config.yml         .config/lazygit/config.yml"
    "pgcli/config               .config/pgcli/config"
    "duckdbrc                   .duckdbrc"
    "bin/clipcopy               .local/bin/clipcopy"
)
# 只在 macOS 铺的
MACOS_LINKS=(
    "ghostty/config             .config/ghostty/config"
)

link_one() {
    local rel="$1" dst_rel="$2"
    local src="$ROOT/config/$rel" dst="$HOME/$dst_rel"

    [[ -e "$src" ]] || { warn "源文件缺失: config/$rel"; return 0; }

    # 已经是指向本仓库的软链 → 什么都不用做
    if [[ -L "$dst" && "$(readlink "$dst")" == "$src" ]]; then
        info "$dst_rel 已就位"; return 0
    fi
    # copy 模式下内容一致也算已就位
    if (( COPY )) && [[ -f "$dst" ]] && cmp -s "$src" "$dst"; then
        info "$dst_rel 无变化"; return 0
    fi

    if (( DRY )); then
        [[ -e "$dst" || -L "$dst" ]] && warn "$dst_rel 将被替换（原文件先备份）" \
                                     || info "$dst_rel 将被创建"
        return 0
    fi

    mkdir -p "$(dirname "$dst")"
    if [[ -e "$dst" || -L "$dst" ]]; then
        mv "$dst" "${dst}.bak.$(date +%Y%m%d%H%M%S)"
        warn "$dst_rel 原文件已备份"
    fi
    if (( COPY )); then
        cp "$src" "$dst"; success "$dst_rel 已复制"
    else
        ln -s "$src" "$dst"; success "$dst_rel → config/$rel"
    fi
}

section "铺设配置文件"
for e in "${LINKS[@]}"; do
    read -r rel dst <<< "$e"
    link_one "$rel" "$dst"
done
if [[ "$PLATFORM" == "macos" ]]; then
    for e in "${MACOS_LINKS[@]}"; do
        read -r rel dst <<< "$e"
        link_one "$rel" "$dst"
    done
fi

#===============================================================================
# local.zsh —— 个人定制，只在缺失时从模板创建，之后永不触碰
#===============================================================================
LOCAL_ZSH="$HOME/.config/zsh/local.zsh"
if [[ -f "$LOCAL_ZSH" ]]; then
    info "local.zsh 已存在，保持不动"
elif (( DRY )); then
    info "local.zsh 将从模板创建"
else
    mkdir -p "$(dirname "$LOCAL_ZSH")"
    cp "$ROOT/config/zsh/local.zsh.example" "$LOCAL_ZSH"
    success "local.zsh 已创建（脚本永不覆盖，放心写）"
fi

#===============================================================================
# .zshrc —— 只保留一个托管块，其余逻辑全在 config.zsh 里
#===============================================================================
section ".zshrc"
ZSHRC="$HOME/.zshrc"
(( DRY )) || touch "$ZSHRC"

# 清理更早版本脚本写入的零散块
if [[ -f "$ZSHRC" ]] && grep -qE '^# >>> (quant-env shell integrations|Homebrew 中国高速镜像|Node 国内镜像|zsh-autosuggestions|zsh-syntax-highlighting)' "$ZSHRC"; then
    if (( DRY )); then
        warn ".zshrc 里的旧版配置块将被清理"
    else
        cp "$ZSHRC" "${ZSHRC}.bak.$(date +%Y%m%d%H%M%S)"
        sed -i.tmp -E '/^# >>> (quant-env shell integrations|Homebrew 中国高速镜像|Node 国内镜像|zsh-autosuggestions|zsh-syntax-highlighting)/,/^# <<< /d' "$ZSHRC"
        rm -f "${ZSHRC}.tmp"
        warn "已清理旧版 .zshrc 配置块（原文件已备份）"
    fi
fi

# 更早版本可能留了裸的 brew shellenv / nvm 加载行（没有块标记，删不掉）。
# 这些是你自己的文件内容，不自动动，只提醒。
if [[ -f "$ZSHRC" ]]; then
    grep -q 'brew shellenv' "$ZSHRC" && \
        warn ".zshrc 里还有 brew shellenv（每开一个 shell 约 70ms），config.zsh 已接管 PATH，建议删掉该行"
    grep -q 'NVM_DIR' "$ZSHRC" && \
        warn ".zshrc 里还有 nvm 加载（实测约 1180ms），确认不再需要 nvm 后建议删掉这几行"
    grep -qE 'starship init|zsh-syntax-highlighting|zsh-autosuggestions|config\.zsh' "$ZSHRC" && \
        ! grep -q '^# >>> quant-env >>>' "$ZSHRC" && \
        warn ".zshrc 里有 starship/插件/config.zsh 的裸调用，config.zsh 已包含这些，建议删掉避免重复加载"
fi

if [[ -f "$ZSHRC" ]] && grep -q '^# >>> quant-env >>>' "$ZSHRC"; then
    info ".zshrc 托管块已存在"
elif (( DRY )); then
    info ".zshrc 托管块将被追加"
else
    cat >> "$ZSHRC" <<'RCEOF'

# >>> quant-env >>>
[[ -r "$HOME/.config/zsh/config.zsh" ]] && source "$HOME/.config/zsh/config.zsh"
# <<< quant-env <<<
RCEOF
    success "已写入 .zshrc 托管块"
fi

#===============================================================================
# Git —— 用 git config 写，天然幂等，不动 .gitconfig 里你自己的内容
#===============================================================================
section "Git"
if (( DRY )); then
    info "将设置 git 的 delta pager / merge 配置"
else
    git config --global core.pager 'delta'
    git config --global interactive.diffFilter 'delta --color-only'
    git config --global delta.navigate true
    git config --global delta.line-numbers true
    git config --global delta.side-by-side true
    git config --global delta.syntax-theme 'Catppuccin Macchiato'
    git config --global merge.conflictstyle zdiff3
    git config --global diff.colorMoved default
    success "git delta 配置已写入"
fi

section "完成"
cat <<EOF

配置源在 ${ROOT}/config/ ，$( ((COPY)) && echo "已复制到 ~" || echo "~ 下是指向它的软链——直接改源文件即刻生效" )

常用入口:
  zq                  量化工作区（zellij: agent / run / shell + 系统监控标签）
  yy                  yazi 浏览文件，退出后自动 cd 过去
  pqs/pqh/pqn <file>  parquet 看 schema / 前 N 行 / 行数
  csvh <file>         csv 前 N 行
  dsql "<SQL>"        跑一条 DuckDB SQL
  fe / rgf            fzf 选文件 / ripgrep 搜内容后跳到命中行
EOF
