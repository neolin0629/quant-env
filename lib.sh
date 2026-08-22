#!/usr/bin/env bash
#===============================================================================
# quant-env 共用函数库
# 被 install.sh / deploy.sh source，不要直接执行。
#===============================================================================
[[ -n "${_QUANT_LIB:-}" ]] && return 0
_QUANT_LIB=1

# ── 输出 ─────────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; NC='\033[0m'
info()    { echo -e "${BLUE}[INFO]${NC} $*"; }
success() { echo -e "${GREEN}[✓]${NC} $*"; }
warn()    { echo -e "${YELLOW}[!]${NC} $*"; }
error()   { echo -e "${RED}[✗]${NC} $*"; }
section() { echo -e "\n${CYAN}━━━ $* ━━━${NC}"; }

have() { command -v "$1" &>/dev/null; }

FAILED=()
note_fail() { FAILED+=("$1"); warn "$1 失败，继续"; }

# 末尾统一汇报失败项
report_failures() {
    (( ${#FAILED[@]} )) || return 0
    echo
    warn "以下项目失败: ${FAILED[*]}"
    warn "多半是网络问题，换个 GH_PROXY 重跑即可（脚本幂等，已完成的会跳过）"
}

# ── 平台 ─────────────────────────────────────────────────────────────────────
case "$(uname -s)" in
    Darwin) PLATFORM="macos" ;;
    Linux)  PLATFORM="linux" ;;
    *)      error "不支持的系统: $(uname -s)"; exit 1 ;;
esac

# ── 架构 ─────────────────────────────────────────────────────────────────────
# 只有 Linux 分支用得到：macOS 上 brew 自己处理 Intel / Apple Silicon 的差异，
# 唯一需要区分的是 Homebrew 前缀，那在 config/zsh/config.zsh 里运行时探测。
case "$(uname -m)" in
    x86_64|amd64)
        ARCH_RUST="x86_64-unknown-linux-gnu"
        ARCH_MUSL="x86_64-unknown-linux-musl"
        ARCH_GO="x86_64"; ARCH_DEB="amd64"
        ARCH_NODE="x64";  ARCH_NVIM="x86_64" ;;
    aarch64|arm64)
        ARCH_RUST="aarch64-unknown-linux-gnu"
        ARCH_MUSL="aarch64-unknown-linux-musl"
        ARCH_GO="arm64";  ARCH_DEB="arm64"
        ARCH_NODE="arm64"; ARCH_NVIM="arm64" ;;
    *)  error "不支持的架构: $(uname -m)"; exit 1 ;;
esac

BIN_DIR="${BIN_DIR:-$HOME/.local/bin}"

#===============================================================================
# GitHub 加速
#   国内直连 github.com 经常超时，统一走代理前缀。
#   代理失效可换: https://gh-proxy.com / https://ghproxy.net / https://ghfast.top
#   用 ${x-y} 而非 ${x:-y}，这样 GH_PROXY="" 能真正关掉代理。
#===============================================================================
GH_PROXY="${GH_PROXY-https://ghfast.top}"
ghurl() { [[ -n "$GH_PROXY" ]] && echo "${GH_PROXY}/$1" || echo "$1"; }

# 解析仓库最新 tag：先探 redirect（经过的中间设施少），再退回 API
gh_tag() {
    local repo="$1" tag=""
    tag="$(curl -fsSLI -m 12 -o /dev/null -w '%{url_effective}' \
           "https://github.com/${repo}/releases/latest" 2>/dev/null || true)"
    tag="${tag##*/tag/}"
    if [[ -n "$tag" && "$tag" != http* && "$tag" != */* ]]; then echo "$tag"; return 0; fi

    tag="$(curl -fsSL -m 12 "https://api.github.com/repos/${repo}/releases/latest" 2>/dev/null \
           | grep -m1 '"tag_name"' | cut -d'"' -f4 || true)"
    [[ -n "$tag" ]] && { echo "$tag"; return 0; }
    return 1
}

# gh_install <检测命令> <owner/repo> <资源名模板> [要提取的二进制名...]
#   模板里可用 {tag}（如 v1.2.3）和 {ver}（如 1.2.3）；不含占位符则走 latest/download
#   注意: 本函数永远 return 0，失败只记进 FAILED 交由末尾汇总，
#         否则 set -e 会让单个工具下载失败中断整个安装。
gh_install() {
    local cmd="$1" repo="$2" tmpl="$3"; shift 3
    local bins=("$@"); [[ ${#bins[@]} -eq 0 ]] && bins=("$cmd")

    if have "$cmd"; then info "$cmd 已安装，跳过"; return 0; fi

    local asset="$tmpl" url tag
    if [[ "$tmpl" == *"{ver}"* || "$tmpl" == *"{tag}"* ]]; then
        if ! tag="$(gh_tag "$repo")"; then note_fail "$cmd（取不到版本号）"; return 0; fi
        asset="${tmpl//\{tag\}/$tag}"; asset="${asset//\{ver\}/${tag#v}}"
        url="$(ghurl "https://github.com/${repo}/releases/download/${tag}/${asset}")"
    else
        url="$(ghurl "https://github.com/${repo}/releases/latest/download/${asset}")"
    fi

    info "安装 $cmd  ←  ${repo}/${asset}"
    local tmp; tmp="$(mktemp -d)"
    local ok=1
    case "$asset" in
        *.tar.gz|*.tgz) curl -fsSL -m 300 "$url" | tar xz -C "$tmp" || ok=0 ;;
        *.tar.xz)       curl -fsSL -m 300 "$url" | tar xJ -C "$tmp" || ok=0 ;;
        *.tar.bz2)      curl -fsSL -m 300 "$url" | tar xj -C "$tmp" || ok=0 ;;
        *.zip)          curl -fsSL -m 300 -o "$tmp/a.zip" "$url" && unzip -q "$tmp/a.zip" -d "$tmp" || ok=0 ;;
        *)              curl -fsSL -m 300 -o "$tmp/${bins[0]}" "$url" || ok=0 ;;
    esac
    if (( ! ok )); then rm -rf "$tmp"; note_fail "$cmd（下载/解包失败）"; return 0; fi

    local b src got=0
    for b in "${bins[@]}"; do
        src="$(find "$tmp" -type f -name "$b" -print -quit)"
        if [[ -n "$src" ]]; then install -Dm755 "$src" "$BIN_DIR/$b"; got=1; fi
    done
    rm -rf "$tmp"

    if (( got )); then success "$cmd 已安装 → $BIN_DIR"; return 0; fi
    note_fail "$cmd（包内未找到二进制）"; return 0
}
