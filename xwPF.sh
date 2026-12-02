#!/bin/bash

# xwPF - Realm 端口转发管理工具
# Bootstrap 引导器 + 入口

INSTALL_DIR="/usr/local/bin"
LIB_DIR="$INSTALL_DIR/lib"
SHORTCUT_PATH="/usr/local/bin/pf"

# 仓库地址：更新检测与文件下载的唯一来源（本仓库 fork）
# 可用 REPO_RAW_URL 环境变量覆盖，例如指向上游：
#   REPO_RAW_URL=https://raw.githubusercontent.com/zywe03/realm-xwPF/main pf
REPO_RAW_URL="${REPO_RAW_URL-https://raw.githubusercontent.com/2253845067/realm-xwPF/main}"

# GitHub 加速代理（国内服务器直连常失败）；GH_PROXY="" 可强制走直连
GH_PROXY="${GH_PROXY-https://v4.gh-proxy.org/}"

# 模块列表（加载顺序）
LIB_FILES=("core.sh" "rules.sh" "server.sh" "realm.sh" "ui.sh")

_RED='\033[0;31m'
_GREEN='\033[0;32m'
_YELLOW='\033[1;33m'
_BLUE='\033[0;34m'
_NC='\033[0m'

# 给 GitHub 地址套加速前缀（bootstrap 阶段 lib 尚未加载，故独立实现）
_gh_url() {
    local url="$1"
    local proxy="${GH_PROXY:-}"

    case "$url" in
        *github.com/*|*githubusercontent.com/*) ;;
        *)
            printf '%s\n' "$url"
            return 0
            ;;
    esac

    [ -z "$proxy" ] && { printf '%s\n' "$url"; return 0; }

    case "$url" in
        "${proxy%/}/"*) ;;
        *) url="${proxy%/}/${url}" ;;
    esac

    printf '%s\n' "$url"
}

# 下载函数：加速源优先、失败自动回退直连；先写临时文件再原子替换，避免下载中断截断目标
_download() {
    local url="$1" target="$2"
    local tmp_dir tmp u
    tmp_dir=$(mktemp -d "${target}.download.XXXXXX") || return 1
    tmp="$tmp_dir/file"

    for u in "$(_gh_url "$url")" "$url"; do
        rm -f -- "$tmp"
        if { curl -fsSL --connect-timeout 10 --max-time 120 "$u" -o "$tmp" 2>/dev/null && [ -s "$tmp" ]; } ||
           { rm -f -- "$tmp"; wget -q -T 10 -t 1 -O "$tmp" "$u" 2>/dev/null && [ -s "$tmp" ]; }; then
            if mv -fT -- "$tmp" "$target"; then
                rmdir "$tmp_dir"
                return 0
            fi
        fi
    done

    rm -f -- "$tmp"
    rmdir "$tmp_dir"
    return 1
}

# 安装/更新脚本文件到系统（幂等）
_bootstrap() {
    echo -e "${_YELLOW}正在安装/更新脚本文件...${_NC}"

    mkdir -p "$LIB_DIR"

    if _download "$REPO_RAW_URL/xwPF.sh" "$INSTALL_DIR/xwPF.sh"; then
        chmod +x "$INSTALL_DIR/xwPF.sh"
        echo -e "  ${_GREEN}✓${_NC} xwPF.sh"
    else
        echo -e "  ${_RED}✗${_NC} xwPF.sh 下载失败"
        return 1
    fi

    local failed=0
    for f in "${LIB_FILES[@]}"; do
        if _download "$REPO_RAW_URL/lib/$f" "$LIB_DIR/$f"; then
            echo -e "  ${_GREEN}✓${_NC} lib/$f"
        else
            echo -e "  ${_RED}✗${_NC} lib/$f 下载失败"
            failed=1
        fi
    done

    [ "$failed" -eq 1 ] && return 1

    ln -sf "$INSTALL_DIR/xwPF.sh" "$SHORTCUT_PATH"
    echo -e "${_GREEN}✓ 快捷命令已创建: pf${_NC}"

    echo -e "${_GREEN}=== 脚本安装完成${_NC}"
    echo ""
}

_load_libs() {
    if [ ! -d "$LIB_DIR" ] || [ ! -f "$LIB_DIR/core.sh" ]; then
        echo -e "${_RED}错误: 未找到模块目录，请先安装${_NC}"
        echo -e "${_BLUE}wget -qO- $(_gh_url "${REPO_RAW_URL}/xwPF.sh") | sudo bash -s install${_NC}"
        return 1
    fi

    for f in "${LIB_FILES[@]}"; do
        if [ -f "$LIB_DIR/$f" ]; then
            source "$LIB_DIR/$f"
        else
            echo -e "${_RED}错误: 缺少模块 $f${_NC}"
            return 1
        fi
    done
}

case "${1:-}" in
    install)
        [ "$(id -u)" -ne 0 ] && { echo -e "${_RED}错误: 需要 root 权限${_NC}"; exit 1; }
        _bootstrap || exit 1
        _load_libs || exit 1
        _SKIP_SCRIPT_UPDATE=1 smart_install
        ;;
    *)
        _load_libs || exit 1
        main "$@"
        ;;
esac
