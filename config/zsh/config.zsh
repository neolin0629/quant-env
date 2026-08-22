# ═══════════════════════════════════════════════════════════════════════════
# config.zsh —— quant-env 管理，~/.config/zsh/config.zsh 是指向本文件的软链
# 直接改本文件即刻生效。个人定制请写 ~/.config/zsh/local.zsh（本文件末尾会 source 它）
# ═══════════════════════════════════════════════════════════════════════════

# ── PATH / 语言环境 ────────────────────────────────────────────────────────
typeset -U path PATH fpath          # 自动去重，防止嵌套 shell 把 PATH 撑爆
export LANG="${LANG:-C.UTF-8}"

path=(
  "$HOME/.local/bin"        # gh release 二进制 + uv tool shim
  "$HOME/.local/node/bin"   # Node LTS（不用 nvm，省掉每次开 shell 的几百毫秒）
  $path
)

if [[ "$OSTYPE" == darwin* ]]; then
  IS_MAC=1
  # Apple Silicon 是 /opt/homebrew，Intel 是 /usr/local —— 探测而不是写死
  if [[ -z "${HOMEBREW_PREFIX:-}" ]]; then
    if [[ -x /opt/homebrew/bin/brew ]]; then
      HOMEBREW_PREFIX=/opt/homebrew
    elif [[ -x /usr/local/bin/brew ]]; then
      HOMEBREW_PREFIX=/usr/local
    fi
  fi
  export HOMEBREW_PREFIX
  # 手动补齐 `brew shellenv` 里真正有用的部分，不去 fork brew
  # （实测 fork 一次 brew 要 70ms，每开一个 shell 都要花）
  if [[ -n "${HOMEBREW_PREFIX:-}" ]]; then
    path=("$HOMEBREW_PREFIX/bin" "$HOMEBREW_PREFIX/sbin" $path)
    # Apple Silicon 的 /opt/homebrew 不在系统默认 manpath 里，不补就查不到 brew 装的 man
    export MANPATH="$HOMEBREW_PREFIX/share/man${MANPATH+:$MANPATH}:"
    export INFOPATH="$HOMEBREW_PREFIX/share/info${INFOPATH:+:$INFOPATH}"
  fi
  # keg-only 的包不会进 PATH，psql / pg_dump 就藏在 libpq 里
  [[ -d "$HOMEBREW_PREFIX/opt/libpq/bin" ]] && path=("$HOMEBREW_PREFIX/opt/libpq/bin" $path)

  # Homebrew 国内镜像
  export HOMEBREW_API_DOMAIN="https://mirrors.tuna.tsinghua.edu.cn/homebrew-bottles/api"
  export HOMEBREW_BOTTLE_DOMAIN="https://mirrors.tuna.tsinghua.edu.cn/homebrew-bottles"
  export HOMEBREW_BREW_GIT_REMOTE="https://mirrors.tuna.tsinghua.edu.cn/git/homebrew/brew.git"
  export HOMEBREW_CORE_GIT_REMOTE="https://mirrors.tuna.tsinghua.edu.cn/git/homebrew/homebrew-core.git"
else
  IS_MAC=0
fi

# ── 编辑器 ─────────────────────────────────────────────────────────────────
export EDITOR="nvim"                      # 终端里快速改配置
if command -v zed >/dev/null 2>&1; then   # macOS / 有 GUI 的机器
  export VISUAL="zed --wait"
else                                      # headless Debian 自动回退
  export VISUAL="$EDITOR"
fi

export PAGER="less"
export LESS="-FRi"                        # 内容不足一屏直接输出 / 保留颜色 / 智能大小写

# bat 主题只在装好了才设，否则 bat 会报 unknown theme
[[ -f "$HOME/.config/bat/themes/Catppuccin Macchiato.tmTheme" ]] && \
  export BAT_THEME="Catppuccin Macchiato"

# ── 历史 ───────────────────────────────────────────────────────────────────
HISTFILE="$HOME/.zsh_history"
HISTSIZE=200000
SAVEHIST=200000
setopt EXTENDED_HISTORY        # 记时间戳
setopt SHARE_HISTORY           # 多窗口共享（agent 一个窗口、你一个窗口时很有用）
setopt HIST_IGNORE_ALL_DUPS    # 重复命令只留最后一条
setopt HIST_IGNORE_SPACE       # 空格开头的命令不入库（临时敲带密钥的命令用）
setopt HIST_REDUCE_BLANKS
setopt HIST_VERIFY             # 历史展开先回显再执行

# ── 其它行为 ───────────────────────────────────────────────────────────────
setopt AUTO_CD                 # 直接敲目录名即 cd
setopt AUTO_PUSHD PUSHD_IGNORE_DUPS PUSHD_SILENT
setopt INTERACTIVE_COMMENTS    # 交互式下允许 # 注释
setopt NO_BEEP
setopt NO_FLOW_CONTROL         # 释放 Ctrl+S / Ctrl+Q

bindkey -e
bindkey '^[[1;5C' forward-word          # Ctrl+→
bindkey '^[[1;5D' backward-word         # Ctrl+←
bindkey '^[[3~'   delete-char           # Delete
bindkey '^[[H'    beginning-of-line
bindkey '^[[F'    end-of-line

# ── 补全（缓存 24 小时，避免每次开 shell 全量安全检查）──────────────────────
autoload -Uz compinit
if [[ -n $HOME/.zcompdump(N.mh-24) ]]; then
  compinit -C
else
  compinit
fi
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'   # 大小写模糊匹配
zstyle ':completion:*' menu select
zstyle ':completion:*:descriptions' format '%F{yellow}%d%f'

# ── zsh-autosuggestions ────────────────────────────────────────────────────
for _p in \
  /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh \
  "${HOMEBREW_PREFIX:-/nonexistent}/share/zsh-autosuggestions/zsh-autosuggestions.zsh"
do
  [[ -r "$_p" ]] && { source "$_p"; break; }
done
export ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=#6e738d"   # catppuccin overlay0
export ZSH_AUTOSUGGEST_BUFFER_MAX_SIZE=25             # 长命令行不再逐字比对

# ── starship ───────────────────────────────────────────────────────────────
command -v starship >/dev/null 2>&1 && eval "$(starship init zsh)"

# ── fzf ────────────────────────────────────────────────────────────────────
export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git --exclude __pycache__ --exclude .venv'
export FZF_DEFAULT_OPTS="
  --height 80% --layout=reverse --border rounded
  --bind '?:toggle-preview'
  --bind 'ctrl-d:preview-page-down,ctrl-u:preview-page-up'
  --bind 'ctrl-y:execute-silent(echo -n {} | clipcopy)'
"
# Ctrl+T 找文件：目录用 eza 树，文件用 bat
export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
export FZF_CTRL_T_OPTS="
  --preview '
    if [ -d {} ]; then
      eza --tree --color=always --level=2 {} 2>/dev/null || ls {}
    else
      bat --color=always --style=numbers --terminal-width=\$FZF_PREVIEW_COLUMNS {} 2>/dev/null || cat {}
    fi
  '
  --bind 'ctrl-e:execute(\${EDITOR:-nvim} {})'
"
export FZF_ALT_C_COMMAND='fd --type d --hidden --exclude .git'
export FZF_ALT_C_OPTS="--preview 'eza --tree --color=always --level=2 {} 2>/dev/null || ls {}'"
export FZF_CTRL_R_OPTS="--preview-window=hidden"

if command -v fzf >/dev/null 2>&1; then
  eval "$(fzf --zsh 2>/dev/null)" || true    # fzf < 0.48 没有 --zsh，忽略即可
fi

# ── zoxide ─────────────────────────────────────────────────────────────────
if command -v zoxide >/dev/null 2>&1; then
  eval "$(zoxide init zsh --cmd z)"
  export _ZO_FZF_OPTS="
    --preview 'eza --tree --color=always --level=2 {2..}'
    --preview-window=right:40%
    --bind '?:toggle-preview'
  "
fi

# ── 别名 ───────────────────────────────────────────────────────────────────
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'

alias ls='eza --color=always --group-directories-first'
alias ll='eza -lh --color=always --group-directories-first --git'
alias la='eza -lah --color=always --group-directories-first --git'
alias lt='eza --tree --level=2 --color=always'
alias lt3='eza --tree --level=3 --color=always'
alias cat='bat --paging=never'

alias lg='lazygit'
alias gs='git status -sb'
alias gd='git diff'
alias gl='git log --oneline --graph --decorate -20'

alias py='uv run python'
alias uvr='uv run'
alias uvs='uv sync'

alias cpy='clipcopy'
alias zj='zellij'

# ── 函数 ───────────────────────────────────────────────────────────────────

# fe: fzf 多选文件后用 $EDITOR 打开（文件名含空格也安全）
fe() {
  local -a files
  files=("${(@f)$(fzf --multi --preview 'bat --color=always --terminal-width=$FZF_PREVIEW_COLUMNS {} 2>/dev/null || cat {}')}")
  (( ${#files} )) && ${EDITOR:-nvim} "${files[@]}"
}

# rgf: ripgrep → fzf → 直接跳到命中行
rgf() {
  rg --color=always --line-number --no-heading --smart-case "$@" \
    | fzf --ansi --delimiter=: \
          --preview 'bat --color=always {1} --highlight-line {2} --terminal-width=$FZF_PREVIEW_COLUMNS' \
          --preview-window='right:55%:+{2}-5' \
          --bind 'enter:execute(${EDITOR:-nvim} +{2} {1})'
}

# yy: yazi 退出后 cd 到它最后停留的目录
yy() {
  local tmp cwd
  tmp="$(mktemp -t yazi-cwd.XXXXXX)"
  yazi "$@" --cwd-file="$tmp"
  cwd="$(cat "$tmp" 2>/dev/null)"
  rm -f "$tmp"
  [[ -n "$cwd" && "$cwd" != "$PWD" ]] && cd "$cwd"
}

mkcd() { mkdir -p "$1" && cd "$1"; }

# zq: 打开/回到量化工作区
zq() {
  zellij attach quant 2>/dev/null || \
    zellij --session quant --layout "$HOME/.config/zellij/layouts/quant.kdl"
}

# ── 数据速查（DuckDB，不落盘、不起 Python）────────────────────────────────
pqs()  { duckdb -c "DESCRIBE SELECT * FROM read_parquet('$1')"; }          # 看 schema
pqh()  { duckdb -c "SELECT * FROM read_parquet('$1') LIMIT ${2:-20}"; }    # 看前 N 行
pqn()  { duckdb -c "SELECT count(*) AS n_rows FROM read_parquet('$1')"; }  # 看行数
csvh() { duckdb -c "SELECT * FROM read_csv_auto('$1') LIMIT ${2:-20}"; }
dsql() { duckdb -c "$1"; }                                                 # 跑任意 SQL

# ── 个人定制（本文件不会被脚本覆盖）────────────────────────────────────────
[[ -r "$HOME/.config/zsh/local.zsh" ]] && source "$HOME/.config/zsh/local.zsh"

# ── zsh-syntax-highlighting 必须放最后 ─────────────────────────────────────
# 它要在所有会注册 ZLE widget 的东西（fzf / zoxide / autosuggestions）之后加载
for _p in \
  /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh \
  "${HOMEBREW_PREFIX:-/nonexistent}/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
do
  [[ -r "$_p" ]] && { source "$_p"; break; }
done
unset _p
