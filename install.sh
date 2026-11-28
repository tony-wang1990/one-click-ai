#!/usr/bin/env bash
# =============================================================================
# one-click-ai - 一键部署自托管AI助手全家桶
# One-Click Self-Hosted AI Assistant Suite Installer
#
# 支持系统: Ubuntu 20.04/22.04/24.04, Debian 11/12, CentOS 8/9, Rocky Linux 8/9
# Supported: Ubuntu 20.04/22.04/24.04, Debian 11/12, CentOS 8/9, Rocky Linux 8/9
#
# 作者/Author: one-click-ai Contributors
# 仓库/Repo: https://github.com/tony-wang1990/one-click-ai
# 许可/License: MIT
# =============================================================================

set -euo pipefail

# 注意：不要在这里设置 IFS=$'\n\t' 之类的受限 IFS，
# 脚本依赖默认 IFS 对命令字符串做空格分词（如 PKG_UPDATE/PKG_INSTALL 数组展开
# 与 read -ra 拆分多模型选择），受限 IFS 会导致这些调用整体被当成一条不存在的命令
# Do NOT set a restricted IFS here: the script relies on the default IFS
# for word-splitting command strings and multi-model selection (read -ra).

# =============================================================================
# 全局变量 / Global Variables
# =============================================================================
readonly SCRIPT_VERSION="1.0.0"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
readonly LOG_FILE="/var/log/one-click-ai-install.log"
readonly INSTALL_DIR="/opt/one-click-ai"
readonly COMPOSE_FILE="${INSTALL_DIR}/docker-compose.yml"
readonly ENV_FILE="${INSTALL_DIR}/.env"
readonly NGINX_CONF_DIR="/etc/nginx/conf.d"
readonly ACME_HOME="/root/.acme.sh"
# 注意：这两个端口不要加 readonly，start_services 会 source .env，
# .env 里同样定义了 WEBUI_PORT/OLLAMA_PORT，readonly 会导致赋值失败
# （"readonly variable"）并触发 set -e 退出。默认值与 .env 生成值一致。
WEBUI_PORT="3000"
OLLAMA_PORT="11434"
readonly MIN_DISK_GB=20
readonly MIN_RAM_GB=4

# =============================================================================
# 颜色定义 / Color Definitions
# =============================================================================
setup_colors() {
    if [[ -t 1 ]] && [[ "$(tput colors 2>/dev/null || echo 0)" -ge 8 ]]; then
        RED='\033[0;31m'
        GREEN='\033[0;32m'
        YELLOW='\033[1;33m'
        BLUE='\033[0;34m'
        CYAN='\033[0;36m'
        MAGENTA='\033[0;35m'
        BOLD='\033[1m'
        DIM='\033[2m'
        RESET='\033[0m'
    else
        RED='' GREEN='' YELLOW='' BLUE='' CYAN='' MAGENTA='' BOLD='' DIM='' RESET=''
    fi
    readonly RED GREEN YELLOW BLUE CYAN MAGENTA BOLD DIM RESET
}

# =============================================================================
# 日志与输出函数 / Logging & Output Functions
# =============================================================================
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "${LOG_FILE}" 2>/dev/null || true
}

info() {
    echo -e "${CYAN}[INFO]${RESET} $*"
    log "INFO: $*"
}

success() {
    echo -e "${GREEN}[✓]${RESET} $*"
    log "SUCCESS: $*"
}

warn() {
    echo -e "${YELLOW}[⚠]${RESET} $*"
    log "WARN: $*"
}

error() {
    echo -e "${RED}[✗]${RESET} $*" >&2
    log "ERROR: $*"
}

fatal() {
    error "$*"
    error "安装失败，请查看日志: ${LOG_FILE}"
    error "Installation failed, check log: ${LOG_FILE}"
    exit 1
}

step() {
    echo ""
    echo -e "${BOLD}${BLUE}══════════════════════════════════════${RESET}"
    echo -e "${BOLD}${BLUE}  $*${RESET}"
    echo -e "${BOLD}${BLUE}══════════════════════════════════════${RESET}"
    log "STEP: $*"
}

# =============================================================================
# ASCII Logo
# =============================================================================
print_logo() {
    echo -e "${CYAN}"
    cat << 'LOGO'
  ___  _ __   ___        ___ _ _      _          _    ___ 
 / _ \| '_ \ / _ \      / __| (_) ___| | __     / \  |_ _|
| | | | | | |  __/     | (__| | |/ __| |/ /    / _ \  | | 
| |_| | | | | __|___    \___|_|_|\___|_|\_\   / ___ \ | | 
 \___/|_| |_|\___|___\                       /_/   \_\___|
LOGO
    echo -e "${RESET}"
    echo -e "${BOLD}  one-click-ai v${SCRIPT_VERSION}${RESET}"
    echo -e "${DIM}  一键部署自托管AI助手全家桶 | Self-Hosted AI Suite${RESET}"
    echo -e "${DIM}  https://github.com/tony-wang1990/one-click-ai${RESET}"
    echo ""
}

# =============================================================================
# 系统检测 / System Detection
# =============================================================================
detect_os() {
    if [[ -f /etc/os-release ]]; then
        # shellcheck source=/dev/null
        source /etc/os-release
        OS_ID="${ID:-unknown}"
        OS_NAME="${PRETTY_NAME:-unknown}"
    else
        fatal "无法检测操作系统 / Cannot detect OS"
    fi

    case "${OS_ID}" in
        ubuntu)
            PKG_MANAGER="apt"
            PKG_UPDATE=("apt-get" "update" "-qq")
            PKG_INSTALL=("apt-get" "install" "-y" "-qq")
            FIREWALL_CMD="ufw"
            ;;
        debian)
            PKG_MANAGER="apt"
            PKG_UPDATE=("apt-get" "update" "-qq")
            PKG_INSTALL=("apt-get" "install" "-y" "-qq")
            FIREWALL_CMD="ufw"
            ;;
        centos|rhel|rocky|almalinux)
            PKG_MANAGER="dnf"
            PKG_UPDATE=("dnf" "check-update" "-q")
            PKG_INSTALL=("dnf" "install" "-y" "-q")
            FIREWALL_CMD="firewalld"
            ;;
        *)
            fatal "不支持的操作系统: ${OS_NAME}\nUnsupported OS: ${OS_NAME}"
            ;;
    esac

    info "检测到系统 / Detected OS: ${OS_NAME}"
}

detect_arch() {
    ARCH=$(uname -m)
    case "${ARCH}" in
        x86_64|amd64) ARCH="amd64" ;;
        aarch64|arm64) ARCH="arm64" ;;
        *) fatal "不支持的架构 / Unsupported arch: ${ARCH}" ;;
    esac
    info "系统架构 / Architecture: ${ARCH}"
}

detect_gpu() {
    HAS_NVIDIA_GPU=false

    if command -v nvidia-smi &>/dev/null && nvidia-smi &>/dev/null; then
        HAS_NVIDIA_GPU=true
        GPU_INFO=$(nvidia-smi --query-gpu=name,memory.total --format=csv,noheader 2>/dev/null | head -1 || echo "Unknown GPU")
        success "检测到NVIDIA GPU / Detected NVIDIA GPU: ${GPU_INFO}"
    elif lspci 2>/dev/null | grep -qi "amd.*radeon\|radeon.*amd"; then
        info "检测到AMD GPU / Detected AMD GPU"
    else
        info "未检测到GPU，将使用CPU模式 / No GPU detected, will use CPU mode"
    fi
}

check_root() {
    if [[ "${EUID}" -ne 0 ]]; then
        fatal "请使用root用户运行此脚本\nPlease run as root: sudo bash install.sh"
    fi
}

check_system_resources() {
    step "检查系统资源 / Checking System Resources"

    # 检查磁盘空间：项目数据与 Docker 镜像可能位于不同文件系统
    # （例如 Docker 的 data-root 指向大容量挂载点），统计两者可用空间之和，
    # 同一文件系统只计一次，避免重复计算
    # Disk space: sum free space of the filesystems holding project data
    # and Docker images (a shared filesystem is counted only once)
    local install_parent docker_root install_free docker_free total_free
    local install_dev docker_dev cfg_root
    install_parent="$(dirname "${INSTALL_DIR}")"
    install_free=$(df -BG --output=avail "${install_parent}" | tail -n 1 | tr -dc '0-9')
    install_dev=$(df --output=source "${install_parent}" | tail -n 1 | tr -d ' ')
    docker_root="/var/lib/docker"
    if [[ -f /etc/docker/daemon.json ]]; then
        cfg_root=$(sed -n 's/.*"data-root"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' /etc/docker/daemon.json 2>/dev/null || true)
        [[ -n "${cfg_root}" ]] && docker_root="${cfg_root}"
    fi
    # Docker 数据目录可能尚不存在，用其父目录代替
    if [[ -d "${docker_root}" ]]; then
        docker_free=$(df -BG --output=avail "${docker_root}" | tail -n 1 | tr -dc '0-9')
        docker_dev=$(df --output=source "${docker_root}" | tail -n 1 | tr -d ' ')
    else
        docker_free=$(df -BG --output=avail "$(dirname "${docker_root}")" | tail -n 1 | tr -dc '0-9')
        docker_dev=$(df --output=source "$(dirname "${docker_root}")" | tail -n 1 | tr -d ' ')
    fi
    if [[ "${install_dev}" == "${docker_dev}" ]]; then
        total_free="${install_free}"
    else
        total_free=$((install_free + docker_free))
    fi
    if [[ "${total_free}" -lt "${MIN_DISK_GB}" ]]; then
        fatal "磁盘空间不足！需要至少${MIN_DISK_GB}GB，当前可用${total_free}GB\nInsufficient disk space! Need ${MIN_DISK_GB}GB, available: ${total_free}GB"
    fi
    success "磁盘空间 / Disk space: ${total_free}GB 可用/available"

    # 检查内存
    local total_ram
    total_ram=$(awk '/MemTotal/ {printf "%.0f", $2/1024/1024}' /proc/meminfo)
    if [[ "${total_ram}" -lt "${MIN_RAM_GB}" ]]; then
        warn "内存可能不足，建议至少${MIN_RAM_GB}GB\nLow RAM, recommend at least ${MIN_RAM_GB}GB (found: ${total_ram}GB)"
    else
        success "内存 / RAM: ${total_ram}GB"
    fi

    # 检查CPU核心数
    local cpu_cores
    cpu_cores=$(nproc)
    info "CPU核心数 / CPU cores: ${cpu_cores}"
}

# =============================================================================
# 依赖安装 / Dependency Installation
# =============================================================================
install_dependencies() {
    step "安装基础依赖 / Installing Base Dependencies"

    # 更新软件源（dnf 的 check-update 在有可用更新时返回 100，并非错误）
    "${PKG_UPDATE[@]}" || [[ "${PKG_MANAGER}" == "dnf" ]] || warn "软件源更新失败，继续安装 / Package update failed, continuing..."

    local packages=("curl" "wget" "git" "openssl" "ca-certificates" "gnupg" "lsb-release" "net-tools")

    # 根据系统添加额外包
    case "${PKG_MANAGER}" in
        apt) packages+=("apt-transport-https" "software-properties-common") ;;
        dnf) packages+=("dnf-plugins-core" "epel-release") ;;
    esac

    for pkg in "${packages[@]}"; do
        if ! command -v "${pkg}" &>/dev/null && ! dpkg -l "${pkg}" &>/dev/null 2>&1; then
            info "安装 / Installing: ${pkg}"
            "${PKG_INSTALL[@]}" "${pkg}" || warn "安装 ${pkg} 失败，继续... / Failed to install ${pkg}, continuing..."
        fi
    done

    success "基础依赖安装完成 / Base dependencies installed"
}

# =============================================================================
# Docker 安装 / Docker Installation
# =============================================================================
install_docker() {
    if command -v docker &>/dev/null; then
        local docker_version
        docker_version=$(docker --version | grep -oP '\d+\.\d+\.\d+' | head -1)
        success "Docker 已安装 / Docker already installed: v${docker_version}"
        
        # 确保Docker服务运行
        systemctl enable docker --quiet 2>/dev/null || true
        systemctl start docker 2>/dev/null || true
        return 0
    fi

    step "安装 Docker / Installing Docker"

    info "通过官方脚本安装Docker / Installing Docker via official script..."
    
    # 下载并执行Docker安装脚本
    if curl -fsSL https://get.docker.com -o /tmp/get-docker.sh; then
        bash /tmp/get-docker.sh 2>&1 | tee -a "${LOG_FILE}" || {
            # 备选方案：手动安装
            warn "官方脚本安装失败，尝试手动安装 / Official script failed, trying manual install..."
            install_docker_manual
        }
        rm -f /tmp/get-docker.sh
    else
        warn "无法下载Docker安装脚本，尝试手动安装 / Cannot download install script, trying manual..."
        install_docker_manual
    fi

    # 安装 docker-compose plugin
    info "安装 Docker Compose / Installing Docker Compose..."
    if [[ "${PKG_MANAGER}" == "apt" ]]; then
        "${PKG_INSTALL[@]}" docker-compose-plugin || {
            # 备选：独立安装
            install_docker_compose_standalone
        }
    else
        "${PKG_INSTALL[@]}" docker-compose-plugin || install_docker_compose_standalone
    fi

    systemctl enable docker --quiet
    systemctl start docker

    success "Docker 安装完成 / Docker installed successfully"
    docker --version
}

install_docker_manual() {
    case "${PKG_MANAGER}" in
        apt)
            install -m 0755 -d /etc/apt/keyrings
            curl -fsSL "https://download.docker.com/linux/${OS_ID}/gpg" | \
                gpg --dearmor -o /etc/apt/keyrings/docker.gpg
            chmod a+r /etc/apt/keyrings/docker.gpg
            echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
                https://download.docker.com/linux/${OS_ID} $(. /etc/os-release && echo "${VERSION_CODENAME}") stable" | \
                tee /etc/apt/sources.list.d/docker.list > /dev/null
            "${PKG_UPDATE[@]}"
            "${PKG_INSTALL[@]}" docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
            ;;
        dnf)
            dnf config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo
            "${PKG_INSTALL[@]}" docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
            ;;
    esac
}

install_docker_compose_standalone() {
    info "独立安装 Docker Compose / Installing Docker Compose standalone..."
    local compose_version="v2.24.0"
    local compose_url="https://github.com/docker/compose/releases/download/${compose_version}/docker-compose-linux-${ARCH}"
    mkdir -p /usr/local/lib/docker/cli-plugins
    curl -SL "${compose_url}" -o /usr/local/lib/docker/cli-plugins/docker-compose
    chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
}

check_docker_compose() {
    if docker compose version &>/dev/null 2>&1; then
        success "Docker Compose 可用 / Docker Compose available"
    elif docker-compose --version &>/dev/null 2>&1; then
        # 创建兼容别名
        ln -sf "$(command -v docker-compose)" /usr/local/bin/docker-compose 2>/dev/null || true
        success "Docker Compose (standalone) 可用 / Docker Compose (standalone) available"
    else
        fatal "Docker Compose 不可用 / Docker Compose not available"
    fi
}

# =============================================================================
# 配置目录 / Setup Directories
# =============================================================================
setup_directories() {
    step "创建项目目录 / Creating Project Directories"

    mkdir -p "${INSTALL_DIR}"/{data,ssl,logs,backup}
    mkdir -p "${INSTALL_DIR}/data"/{ollama,webui,nginx}
    mkdir -p "${NGINX_CONF_DIR}"

    # 复制项目文件
    if [[ "${SCRIPT_DIR}" != "${INSTALL_DIR}" ]]; then
        cp -f "${SCRIPT_DIR}/docker-compose.yml" "${INSTALL_DIR}/" 2>/dev/null || \
            generate_compose_file
        cp -f "${SCRIPT_DIR}/.env.example" "${INSTALL_DIR}/.env.example" 2>/dev/null || true
    else
        generate_compose_file
    fi

    success "项目目录创建完成 / Project directories created: ${INSTALL_DIR}"
}

# =============================================================================
# 交互式配置 / Interactive Configuration
# =============================================================================
get_user_config() {
    step "交互式配置 / Interactive Configuration"

    # 获取域名
    while true; do
        echo -e "${YELLOW}请输入您的域名（例如：ai.example.com）${RESET}"
        echo -e "${YELLOW}Enter your domain (e.g., ai.example.com)${RESET}"
        read -rp "Domain: " DOMAIN || fatal "无法读取输入，请在交互式终端中运行安装 / Cannot read input, please run the installer in an interactive terminal"
        DOMAIN="${DOMAIN// /}"  # 去除空格
        if [[ -z "${DOMAIN}" ]]; then
            warn "域名不能为空 / Domain cannot be empty"
        elif [[ ! "${DOMAIN}" =~ ^[a-zA-Z0-9]([a-zA-Z0-9\-]{0,61}[a-zA-Z0-9])?(\.[a-zA-Z0-9]([a-zA-Z0-9\-]{0,61}[a-zA-Z0-9])?)*\.[a-zA-Z]{2,}$ ]]; then
            warn "域名格式不正确 / Invalid domain format: ${DOMAIN}"
        else
            break
        fi
    done
    info "域名 / Domain: ${DOMAIN}"

    # 获取邮箱（用于SSL证书）
    while true; do
        echo -e "${YELLOW}请输入邮箱地址（用于SSL证书通知）${RESET}"
        echo -e "${YELLOW}Enter email address (for SSL certificate notifications)${RESET}"
        read -rp "Email: " EMAIL || fatal "无法读取输入，请在交互式终端中运行安装 / Cannot read input, please run the installer in an interactive terminal"
        EMAIL="${EMAIL// /}"
        if [[ -z "${EMAIL}" ]]; then
            warn "邮箱不能为空 / Email cannot be empty"
        elif [[ ! "${EMAIL}" =~ ^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$ ]]; then
            warn "邮箱格式不正确 / Invalid email format"
        else
            break
        fi
    done
    info "邮箱 / Email: ${EMAIL}"

    # 选择是否启用GPU
    if [[ "${HAS_NVIDIA_GPU}" == "true" ]]; then
        echo -e "${YELLOW}检测到NVIDIA GPU，是否启用GPU加速？(y/n, 默认y)${RESET}"
        echo -e "${YELLOW}NVIDIA GPU detected, enable GPU acceleration? (y/n, default y)${RESET}"
        read -rp "Enable GPU? [y/N]: " ENABLE_GPU_INPUT || true
        ENABLE_GPU="${ENABLE_GPU_INPUT:-y}"
        ENABLE_GPU="${ENABLE_GPU,,}"  # 转小写
    else
        ENABLE_GPU="n"
    fi

    # 选择AI模型
    select_ai_models

    # 生成随机密码（如果需要）
    WEBUI_SECRET_KEY=$(openssl rand -hex 32)
}

# =============================================================================
# AI模型选择 / AI Model Selection
# =============================================================================
select_ai_models() {
    echo ""
    echo -e "${BOLD}${MAGENTA}════════════════════════════════════════${RESET}"
    echo -e "${BOLD}${MAGENTA}  🤖 选择AI模型 / Select AI Models${RESET}"
    echo -e "${BOLD}${MAGENTA}════════════════════════════════════════${RESET}"
    echo ""
    echo -e "  ${CYAN}1)${RESET} ${BOLD}DeepSeek-R1:7B${RESET}  - 推理能力强，适合复杂问题 / Strong reasoning, complex problems"
    echo -e "     💾 显存需求/VRAM: ~5GB  |  磁盘/Disk: ~4.1GB"
    echo ""
    echo -e "  ${CYAN}2)${RESET} ${BOLD}Qwen2.5:7B${RESET}      - 阿里巴巴出品，中文优化 / Alibaba's model, Chinese optimized"
    echo -e "     💾 显存需求/VRAM: ~5GB  |  磁盘/Disk: ~4.4GB"
    echo ""
    echo -e "  ${CYAN}3)${RESET} ${BOLD}Llama3.1:8B${RESET}     - Meta出品，综合表现均衡 / Meta's model, balanced performance"
    echo -e "     💾 显存需求/VRAM: ~6GB  |  磁盘/Disk: ~4.7GB"
    echo ""
    echo -e "  ${CYAN}4)${RESET} ${BOLD}Gemma2:9B${RESET}       - Google出品，代码能力强 / Google's model, strong at code"
    echo -e "     💾 显存需求/VRAM: ~6GB  |  磁盘/Disk: ~5.4GB"
    echo ""
    echo -e "  ${CYAN}5)${RESET} ${BOLD}DeepSeek-R1:1.5B${RESET} - 超轻量，低配VPS也能跑 / Ultra-light, works on low-end VPS"
    echo -e "     💾 显存需求/VRAM: ~1GB  |  磁盘/Disk: ~1.1GB"
    echo ""
    echo -e "  ${CYAN}6)${RESET} 暂不安装模型，之后手动拉取 / Skip model for now"
    echo ""

    SELECTED_MODELS=()

    while true; do
        echo -e "${YELLOW}请输入模型编号（多个用空格或逗号分隔，例如: 1 2 或 1,2）${RESET}"
        echo -e "${YELLOW}Enter model numbers (multiple: space or comma separated, e.g.: 1 2 or 1,2)${RESET}"
        read -rp "Model selection: " model_input || fatal "无法读取输入，请在交互式终端中运行安装 / Cannot read input, please run the installer in an interactive terminal"

        # 解析输入
        # 将逗号替换为空格，然后分割
        model_input="${model_input//,/ }"
        read -ra selections <<< "${model_input}"

        local valid=true
        for sel in "${selections[@]}"; do
            if [[ ! "${sel}" =~ ^[1-6]$ ]]; then
                warn "无效选项: ${sel} / Invalid option: ${sel}"
                valid=false
                break
            fi
        done

        if [[ "${valid}" == "true" ]] && [[ "${#selections[@]}" -gt 0 ]]; then
            break
        fi
        warn "请重新输入 / Please re-enter"
    done

    for sel in "${selections[@]}"; do
        case "${sel}" in
            1) SELECTED_MODELS+=("deepseek-r1:7b") ;;
            2) SELECTED_MODELS+=("qwen2.5:7b") ;;
            3) SELECTED_MODELS+=("llama3.1:8b") ;;
            4) SELECTED_MODELS+=("gemma2:9b") ;;
            5) SELECTED_MODELS+=("deepseek-r1:1.5b") ;;
            6) info "跳过模型安装 / Skipping model installation" ;;
        esac
    done

    if [[ "${#SELECTED_MODELS[@]}" -gt 0 ]]; then
        info "已选择模型 / Selected models: ${SELECTED_MODELS[*]}"

        # 检查所选模型内存需求：模型本身 + 约 2GB（Ollama/WebUI/Docker 开销），
        # 无 GPU 时模型载入内存，显存需求即约等于内存需求。
        # 若内存不足仅警告不阻断（用户可能有 swap 或自行承担风险）。
        local total_ram max_model_ram model_ram required_ram
        total_ram=$(awk '/MemTotal/ {printf "%.0f", $2/1024/1024}' /proc/meminfo)
        max_model_ram=0
        for m in "${SELECTED_MODELS[@]}"; do
            case "${m}" in
                deepseek-r1:7b|qwen2.5:7b) model_ram=5 ;;
                llama3.1:8b|gemma2:9b) model_ram=6 ;;
                deepseek-r1:1.5b) model_ram=1 ;;
                *) model_ram=0 ;;
            esac
            [[ "${model_ram}" -gt "${max_model_ram}" ]] && max_model_ram="${model_ram}"
        done
        required_ram=$((max_model_ram + 2))
        if [[ "${total_ram}" -lt "${required_ram}" ]]; then
            warn "所选模型约需 ${required_ram}GB 内存（模型约 ${max_model_ram}GB + 系统开销约 2GB），当前仅 ${total_ram}GB，运行时可能内存不足，建议改选轻量模型 / Selected model needs ~${required_ram}GB RAM but only ${total_ram}GB available, may run out of memory"
        fi
    fi
}

# =============================================================================
# 生成配置文件 / Generate Configuration Files
# =============================================================================
generate_env_file() {
    info "生成环境变量文件 / Generating .env file..."
    cat > "${ENV_FILE}" << EOF
# =========================================
# one-click-ai 环境配置 / Environment Config
# 生成时间 / Generated: $(date '+%Y-%m-%d %H:%M:%S')
# =========================================

# 域名配置 / Domain Configuration
DOMAIN=${DOMAIN}
EMAIL=${EMAIL}

# 安全密钥（请勿泄露）/ Security Key (keep secret)
WEBUI_SECRET_KEY=${WEBUI_SECRET_KEY}

# 端口配置 / Port Configuration
WEBUI_PORT=${WEBUI_PORT}
OLLAMA_PORT=${OLLAMA_PORT}

# GPU配置 / GPU Configuration
ENABLE_GPU=${ENABLE_GPU}

# 数据目录 / Data Directories
OLLAMA_DATA_DIR=${INSTALL_DIR}/data/ollama
WEBUI_DATA_DIR=${INSTALL_DIR}/data/webui
SSL_DIR=${INSTALL_DIR}/ssl

# 时区 / Timezone
TZ=$(cat /etc/timezone 2>/dev/null || echo "Asia/Shanghai")
EOF
    chmod 600 "${ENV_FILE}"
    success ".env 文件已生成 / .env file generated"
}

generate_compose_file() {
    info "生成 docker-compose.yml..."

    local gpu_config=""
    if [[ "${ENABLE_GPU:-n}" == "y" ]] && [[ "${HAS_NVIDIA_GPU}" == "true" ]]; then
        gpu_config="
    deploy:
      resources:
        reservations:
          devices:
            - driver: nvidia
              count: all
              capabilities: [gpu]"
    fi

    cat > "${COMPOSE_FILE}" << EOF
# =========================================
# one-click-ai Docker Compose 配置
# Generated by one-click-ai v${SCRIPT_VERSION}
# =========================================


networks:
  ai-network:
    driver: bridge
    ipam:
      config:
        - subnet: 172.20.0.0/24

volumes:
  ollama_data:
    driver: local
    driver_opts:
      type: none
      o: bind
      device: \${OLLAMA_DATA_DIR:-/opt/one-click-ai/data/ollama}
  webui_data:
    driver: local
    driver_opts:
      type: none
      o: bind
      device: \${WEBUI_DATA_DIR:-/opt/one-click-ai/data/webui}

services:
  # Ollama - LLM推理引擎 / LLM Inference Engine
  ollama:
    image: ollama/ollama:latest
    container_name: one-click-ai-ollama
    restart: unless-stopped
    networks:
      - ai-network
    volumes:
      - ollama_data:/root/.ollama
    ports:
      - "127.0.0.1:\${OLLAMA_PORT:-11434}:\${OLLAMA_PORT:-11434}"
    environment:
      - OLLAMA_ORIGINS=*
      - OLLAMA_HOST=0.0.0.0
    healthcheck:
      # 注意：ollama 镜像是精简的 ubuntu:24.04，没有 curl，用 curl 做健康检查会永远失败
      # 导致容器 unhealthy、依赖它的 WebUI 无法启动。用自带的 ollama CLI 代替。
      test: ["CMD-SHELL", "OLLAMA_HOST=127.0.0.1:\${OLLAMA_PORT:-11434} ollama list"]
      interval: 30s
      timeout: 10s
      retries: 5
      start_period: 60s${gpu_config}

  # Open-WebUI - Web界面 / Web Interface
  open-webui:
    image: ghcr.io/open-webui/open-webui:main
    container_name: one-click-ai-webui
    restart: unless-stopped
    networks:
      - ai-network
    volumes:
      - webui_data:/app/backend/data
    ports:
      - "127.0.0.1:\${WEBUI_PORT:-3000}:\${WEBUI_PORT:-3000}"
    environment:
      - OLLAMA_BASE_URL=http://ollama:\${OLLAMA_PORT:-11434}
      - WEBUI_SECRET_KEY=\${WEBUI_SECRET_KEY}
      - PORT=\${WEBUI_PORT:-3000}
      - ENABLE_SIGNUP=true
      - WEBUI_AUTH=true
    depends_on:
      ollama:
        condition: service_healthy
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:\${WEBUI_PORT:-3000}/health"]
      interval: 30s
      timeout: 10s
      retries: 5
      start_period: 90s

  # Nginx - 反向代理 / Reverse Proxy
  nginx:
    image: nginx:alpine
    container_name: one-click-ai-nginx
    restart: unless-stopped
    networks:
      - ai-network
    ports:
      - "80:80"
      - "443:443"
    volumes:
      - /etc/nginx/conf.d:/etc/nginx/conf.d:ro
      - \${SSL_DIR:-/opt/one-click-ai/ssl}:/etc/nginx/ssl:ro
      - /var/log/nginx:/var/log/nginx
    depends_on:
      - open-webui
    healthcheck:
      test: ["CMD", "nginx", "-t"]
      interval: 60s
      timeout: 5s
      retries: 3
EOF
    success "docker-compose.yml 已生成 / docker-compose.yml generated"
}

generate_nginx_config() {
    info "生成 Nginx 配置 / Generating Nginx config..."

    cat > "${NGINX_CONF_DIR}/one-click-ai.conf" << EOF
# =========================================
# one-click-ai Nginx 配置
# Domain: ${DOMAIN}
# Generated: $(date '+%Y-%m-%d %H:%M:%S')
# =========================================

# HTTP -> HTTPS 重定向 / HTTP to HTTPS redirect
server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN};

    # Let's Encrypt ACME challenge
    location /.well-known/acme-challenge/ {
        root /var/www/html;
        allow all;
    }

    # 重定向到HTTPS / Redirect to HTTPS
    location / {
        return 301 https://\$host\$request_uri;
    }
}

# HTTPS 主配置 / HTTPS Main Config
server {
    listen 443 ssl;
    listen [::]:443 ssl;
    http2 on;
    server_name ${DOMAIN};

    # SSL 证书 / SSL Certificates
    ssl_certificate     /etc/nginx/ssl/fullchain.pem;
    ssl_certificate_key /etc/nginx/ssl/privkey.pem;

    # SSL 安全配置 / SSL Security Config
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_ciphers ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:DHE-RSA-AES128-GCM-SHA256;
    ssl_prefer_server_ciphers off;
    ssl_session_cache shared:SSL:10m;
    ssl_session_timeout 1d;
    ssl_session_tickets off;

    # HSTS (慎用，启用后难以关闭)
    # add_header Strict-Transport-Security "max-age=63072000" always;

    # 安全响应头 / Security Headers
    add_header X-Frame-Options DENY always;
    add_header X-Content-Type-Options nosniff always;
    add_header X-XSS-Protection "1; mode=block" always;
    add_header Referrer-Policy "strict-origin-when-cross-origin" always;

    # 请求大小限制（支持大文件上传）/ Request size limit (for file uploads)
    client_max_body_size 100M;
    client_body_timeout 300s;
    client_header_timeout 300s;

    # Gzip 压缩 / Gzip compression
    gzip on;
    gzip_vary on;
    gzip_proxied any;
    gzip_comp_level 6;
    gzip_types text/plain text/css text/xml application/json application/javascript application/rss+xml application/atom+xml image/svg+xml;

    # 反向代理到 Open-WebUI / Reverse proxy to Open-WebUI
    location / {
        proxy_pass http://open-webui:${WEBUI_PORT};
        proxy_http_version 1.1;

        # WebSocket 支持（SSE流式输出必须）/ WebSocket support (required for SSE streaming)
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";

        # 转发真实IP / Forward real IP
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;

        # 超时设置（AI推理可能需要较长时间）/ Timeout (AI inference may take long)
        proxy_read_timeout 600s;
        proxy_connect_timeout 60s;
        proxy_send_timeout 600s;

        # 缓冲区设置 / Buffer settings
        proxy_buffering off;
        proxy_buffer_size 128k;
        proxy_buffers 4 256k;
        proxy_busy_buffers_size 256k;
    }

    # 健康检查端点 / Health check endpoint
    location /health {
        proxy_pass http://open-webui:${WEBUI_PORT}/health;
        access_log off;
    }

    # 访问日志 / Access logs
    access_log /var/log/nginx/${DOMAIN}-access.log;
    error_log  /var/log/nginx/${DOMAIN}-error.log;
}
EOF
    success "Nginx 配置已生成 / Nginx config generated"
}

# =============================================================================
# SSL 证书申请 / SSL Certificate
# =============================================================================
install_ssl_cert() {
    step "申请 SSL 证书 / Obtaining SSL Certificate"

    # 确保目录存在
    mkdir -p "${INSTALL_DIR}/ssl"
    mkdir -p /var/www/html/.well-known/acme-challenge

    # 检查域名DNS解析
    info "检查域名DNS解析 / Checking DNS resolution..."
    local server_ip
    server_ip=$(curl -s --max-time 5 https://api.ipify.org || \
                curl -s --max-time 5 https://checkip.amazonaws.com || \
                hostname -I | awk '{print $1}')
    
    local domain_ip
    domain_ip=$(getent hosts "${DOMAIN}" | awk '{print $1}' || \
                nslookup "${DOMAIN}" 2>/dev/null | awk '/^Address: / { print $2 }' | tail -1 || echo "")

    if [[ -n "${domain_ip}" ]] && [[ "${server_ip}" != "${domain_ip}" ]]; then
        warn "域名解析IP(${domain_ip})与服务器IP(${server_ip})不一致，SSL申请可能失败"
        warn "Domain IP(${domain_ip}) != Server IP(${server_ip}), SSL may fail"
        echo -e "${YELLOW}是否继续？(y/n) / Continue? (y/n)${RESET}"
        read -rp "[y/N]: " continue_ssl || continue_ssl=""
        if [[ "${continue_ssl,,}" != "y" ]]; then
            warn "跳过SSL证书申请 / Skipping SSL certificate"
            setup_self_signed_cert
            return 0
        fi
    fi

    # 安装 acme.sh
    if [[ ! -f "${ACME_HOME}/acme.sh" ]]; then
        info "安装 acme.sh..."
        curl -fsSL https://get.acme.sh | bash -s -- \
            --install-online \
            --email "${EMAIL}" \
            --accountemail "${EMAIL}" 2>&1 | tee -a "${LOG_FILE}" || {
            fatal "acme.sh 安装失败 / acme.sh installation failed"
        }
        source "${ACME_HOME}/acme.sh.env" 2>/dev/null || true
    fi

    # 申请证书（使用 webroot 方式）
    info "申请证书 / Requesting certificate for: ${DOMAIN}"
    
    # 先启动临时HTTP服务用于验证
    # 如果nginx已运行，直接使用 --webroot
    # 否则使用 --standalone

    local acme_cmd="${ACME_HOME}/acme.sh"
    
    "${acme_cmd}" --set-default-ca --server letsencrypt
    
    # 申请证书
    "${acme_cmd}" --issue \
        --standalone \
        -d "${DOMAIN}" \
        --keylength ec-256 \
        --httpport 80 \
        --force 2>&1 | tee -a "${LOG_FILE}" || {
        warn "Let's Encrypt 申请失败，尝试 ZeroSSL / Let's Encrypt failed, trying ZeroSSL..."
        "${acme_cmd}" --set-default-ca --server zerossl
        "${acme_cmd}" --issue \
            --standalone \
            -d "${DOMAIN}" \
            --keylength ec-256 \
            --httpport 80 2>&1 | tee -a "${LOG_FILE}" || {
            warn "证书申请失败，使用自签名证书 / Certificate failed, using self-signed"
            setup_self_signed_cert
            return 0
        }
    }

    # 安装证书到目标目录
    "${acme_cmd}" --install-cert \
        -d "${DOMAIN}" \
        --ecc \
        --fullchain-file "${INSTALL_DIR}/ssl/fullchain.pem" \
        --key-file "${INSTALL_DIR}/ssl/privkey.pem" \
        --reloadcmd "docker exec one-click-ai-nginx nginx -s reload 2>/dev/null || true"

    # 设置自动续期
    "${acme_cmd}" --install-cronjob 2>/dev/null || true

    chmod 600 "${INSTALL_DIR}/ssl/"*.pem 2>/dev/null || true
    success "SSL 证书申请成功 / SSL certificate obtained successfully"
}

setup_self_signed_cert() {
    warn "生成自签名证书（仅用于测试）/ Generating self-signed certificate (testing only)"
    mkdir -p "${INSTALL_DIR}/ssl"
    openssl req -x509 -nodes -days 365 -newkey ec:<(openssl ecparam -name prime256v1) \
        -keyout "${INSTALL_DIR}/ssl/privkey.pem" \
        -out "${INSTALL_DIR}/ssl/fullchain.pem" \
        -subj "/CN=${DOMAIN}/O=one-click-ai/C=CN" \
        2>/dev/null
    chmod 600 "${INSTALL_DIR}/ssl/"*.pem
    warn "自签名证书已生成，浏览器会显示安全警告 / Self-signed cert generated, browser will show warning"
}

# =============================================================================
# 防火墙配置 / Firewall Configuration
# =============================================================================
configure_firewall() {
    step "配置防火墙 / Configuring Firewall"

    case "${FIREWALL_CMD}" in
        ufw)
            if command -v ufw &>/dev/null; then
                ufw allow 22/tcp comment 'SSH' 2>/dev/null || true
                ufw allow 80/tcp comment 'HTTP' 2>/dev/null || true
                ufw allow 443/tcp comment 'HTTPS' 2>/dev/null || true
                # 确保内网Ollama端口不对外开放
                ufw deny "${OLLAMA_PORT}/tcp" 2>/dev/null || true
                ufw --force enable 2>/dev/null || true
                success "UFW 防火墙配置完成 / UFW firewall configured"
            else
                warn "UFW 未安装，跳过防火墙配置 / UFW not installed, skipping"
            fi
            ;;
        firewalld)
            if systemctl is-active --quiet firewalld 2>/dev/null; then
                firewall-cmd --permanent --add-service=ssh 2>/dev/null || true
                firewall-cmd --permanent --add-service=http 2>/dev/null || true
                firewall-cmd --permanent --add-service=https 2>/dev/null || true
                firewall-cmd --reload 2>/dev/null || true
                success "firewalld 配置完成 / firewalld configured"
            else
                warn "firewalld 未运行，跳过 / firewalld not running, skipping"
            fi
            ;;
    esac
}

# =============================================================================
# 启动服务 / Start Services
# =============================================================================
start_services() {
    step "启动服务 / Starting Services"

    cd "${INSTALL_DIR}"

    # 加载环境变量
    set -a
    # shellcheck source=/dev/null
    source "${ENV_FILE}"
    set +a

    # 拉取镜像
    info "拉取 Docker 镜像（可能需要几分钟）/ Pulling Docker images (may take a few minutes)..."
    docker compose pull 2>&1 | tee -a "${LOG_FILE}" || warn "部分镜像拉取失败，继续启动 / Some images failed to pull"

    # 启动服务
    info "启动容器 / Starting containers..."
    docker compose up -d 2>&1 | tee -a "${LOG_FILE}"

    # 等待服务就绪
    info "等待服务启动（约60秒）/ Waiting for services to start (about 60s)..."
    local max_wait=120
    local waited=0
    while [[ "${waited}" -lt "${max_wait}" ]]; do
        if curl -sf "http://127.0.0.1:${WEBUI_PORT}/health" &>/dev/null; then
            break
        fi
        sleep 5
        waited=$((waited + 5))
        echo -n "."
    done
    echo ""

    if curl -sf "http://127.0.0.1:${WEBUI_PORT}/health" &>/dev/null; then
        success "Open-WebUI 服务已就绪 / Open-WebUI is ready"
    else
        warn "Open-WebUI 可能还在初始化，请稍后访问 / Open-WebUI may still be initializing"
    fi
}

# =============================================================================
# 拉取 AI 模型 / Pull AI Models
# =============================================================================
pull_ai_models() {
    if [[ "${#SELECTED_MODELS[@]}" -eq 0 ]]; then
        info "未选择模型，跳过拉取 / No models selected, skipping"
        return 0
    fi

    step "拉取 AI 模型 / Pulling AI Models"

    for model in "${SELECTED_MODELS[@]}"; do
        info "拉取模型 / Pulling model: ${model}（可能需要较长时间，取决于网络 / may take a while depending on network）"
        docker exec one-click-ai-ollama ollama pull "${model}" 2>&1 | tee -a "${LOG_FILE}" || {
            warn "模型 ${model} 拉取失败，可稍后手动拉取 / Model ${model} pull failed, pull manually later:"
            warn "  docker exec one-click-ai-ollama ollama pull ${model}"
        }
        success "模型 ${model} 拉取完成 / Model ${model} pulled"
    done
}

# =============================================================================
# 创建管理脚本快捷方式 / Create Management Script Shortcut
# =============================================================================
setup_management() {
    # 复制管理脚本
    if [[ -f "${SCRIPT_DIR}/manage.sh" ]]; then
        cp "${SCRIPT_DIR}/manage.sh" "${INSTALL_DIR}/manage.sh"
        chmod +x "${INSTALL_DIR}/manage.sh"
    fi

    # 创建全局命令
    cat > /usr/local/bin/ai-manage << EOF
#!/bin/bash
bash ${INSTALL_DIR}/manage.sh "\$@"
EOF
    chmod +x /usr/local/bin/ai-manage
    success "管理命令已创建 / Management command created: ai-manage"
}

# =============================================================================
# 显示安装结果 / Show Installation Result
# =============================================================================
show_result() {
    echo ""
    echo -e "${GREEN}${BOLD}"
    echo "╔══════════════════════════════════════════════════════╗"
    echo "║          🎉 安装完成！Installation Complete!          ║"
    echo "╚══════════════════════════════════════════════════════╝"
    echo -e "${RESET}"

    echo -e "${BOLD}📌 访问信息 / Access Information:${RESET}"
    echo -e "   🌐 访问地址 / URL:    ${CYAN}https://${DOMAIN}${RESET}"
    echo ""
    echo -e "${BOLD}📌 管理命令 / Management Commands:${RESET}"
    echo -e "   查看状态:   ${CYAN}ai-manage status${RESET}"
    echo -e "   停止服务:   ${CYAN}ai-manage stop${RESET}"
    echo -e "   启动服务:   ${CYAN}ai-manage start${RESET}"
    echo -e "   查看日志:   ${CYAN}ai-manage logs${RESET}"
    echo ""
    echo -e "${BOLD}📌 重要提醒 / Important Notes:${RESET}"
    echo -e "   1. 首次访问需要注册管理员账号 / First visit requires admin registration"
    echo -e "   2. 安装日志 / Install log: ${LOG_FILE}"
    echo -e "   3. 安装目录 / Install dir: ${INSTALL_DIR}"
    echo ""

    if [[ "${#SELECTED_MODELS[@]}" -gt 0 ]]; then
        echo -e "${BOLD}📌 已安装模型 / Installed Models:${RESET}"
        for model in "${SELECTED_MODELS[@]}"; do
            echo -e "   ✓ ${model}"
        done
        echo ""
    fi

    echo -e "${DIM}如遇问题请查看: https://github.com/tony-wang1990/one-click-ai/issues${RESET}"
    echo ""
}

# =============================================================================
# 错误处理与清理 / Error Handling & Cleanup
# =============================================================================
cleanup_on_error() {
    local exit_code=$?
    if [[ ${exit_code} -ne 0 ]]; then
        echo ""
        error "安装过程中发生错误 (退出码: ${exit_code}) / Installation error (exit code: ${exit_code})"
        error "查看日志 / Check log: ${LOG_FILE}"
        echo ""
        echo -e "${YELLOW}是否要清理已安装的文件？/ Clean up installed files? (y/n)${RESET}"
        read -rp "[y/N]: " cleanup_input || cleanup_input=""
        if [[ "${cleanup_input,,}" == "y" ]]; then
            info "清理中 / Cleaning up..."
            cd "${INSTALL_DIR}" 2>/dev/null && docker compose down -v 2>/dev/null || true
            # 不删除数据目录，保留日志
        fi
    fi
}
trap cleanup_on_error EXIT

# =============================================================================
# 主函数 / Main Function
# =============================================================================
main() {
    # 初始化日志目录
    mkdir -p "$(dirname "${LOG_FILE}")" 2>/dev/null || true
    touch "${LOG_FILE}" 2>/dev/null || LOG_FILE="/tmp/one-click-ai-install.log"

    setup_colors
    print_logo

    log "=== one-click-ai 安装开始 / Installation started ==="
    log "版本 / Version: ${SCRIPT_VERSION}"
    log "命令 / Command: $0 $*"

    # 预检查
    check_root
    detect_os
    detect_arch
    detect_gpu
    check_system_resources

    # 安装依赖
    install_dependencies
    install_docker
    check_docker_compose

    # 用户配置
    get_user_config

    # 生成配置文件
    setup_directories
    generate_env_file
    generate_compose_file
    generate_nginx_config

    # SSL证书
    install_ssl_cert

    # 防火墙
    configure_firewall

    # 启动服务
    start_services

    # 拉取模型
    pull_ai_models

    # 设置管理工具
    setup_management

    # 显示结果
    show_result

    log "=== 安装完成 / Installation completed ==="

    # 重置错误处理（正常退出不清理）
    trap - EXIT
}

main "$@"
