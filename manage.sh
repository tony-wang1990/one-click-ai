#!/usr/bin/env bash
# =============================================================================
# one-click-ai 管理脚本 / Management Script
# 用于日常管理已安装的AI助手服务
# =============================================================================

set -euo pipefail
IFS=$'\n\t'

readonly INSTALL_DIR="/opt/one-click-ai"
readonly ENV_FILE="${INSTALL_DIR}/.env"
readonly COMPOSE_FILE="${INSTALL_DIR}/docker-compose.yml"
readonly LOG_DIR="${INSTALL_DIR}/logs"
readonly BACKUP_DIR="${INSTALL_DIR}/backup"

# =============================================================================
# 颜色定义 / Color Definitions
# =============================================================================
if [[ -t 1 ]] && [[ "$(tput colors 2>/dev/null || echo 0)" -ge 8 ]]; then
    RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
    BLUE='\033[0;34m'; CYAN='\033[0;36m'; MAGENTA='\033[0;35m'
    BOLD='\033[1m'; DIM='\033[2m'; RESET='\033[0m'
else
    RED=''; GREEN=''; YELLOW=''; BLUE=''; CYAN=''; MAGENTA=''; BOLD=''; DIM=''; RESET=''
fi

# =============================================================================
# 输出函数 / Output Functions
# =============================================================================
info()    { echo -e "${CYAN}[INFO]${RESET} $*"; }
success() { echo -e "${GREEN}[✓]${RESET} $*"; }
warn()    { echo -e "${YELLOW}[⚠]${RESET} $*"; }
error()   { echo -e "${RED}[✗]${RESET} $*" >&2; }
fatal()   { error "$*"; exit 1; }

# =============================================================================
# 前置检查 / Prerequisite Checks
# =============================================================================
check_install() {
    if [[ ! -f "${COMPOSE_FILE}" ]]; then
        fatal "未找到安装文件，请先运行 install.sh\nInstallation not found, please run install.sh first"
    fi
    if [[ ! -f "${ENV_FILE}" ]]; then
        fatal "未找到环境配置文件: ${ENV_FILE}\nEnv file not found: ${ENV_FILE}"
    fi
}

check_root() {
    if [[ "${EUID}" -ne 0 ]]; then
        fatal "请使用root权限运行 / Please run as root: sudo ai-manage"
    fi
}

load_env() {
    # shellcheck source=/dev/null
    set -a; source "${ENV_FILE}"; set +a
}

cd_install() {
    cd "${INSTALL_DIR}" || fatal "无法进入安装目录 / Cannot cd to ${INSTALL_DIR}"
}

# =============================================================================
# 服务状态 / Service Status
# =============================================================================
cmd_status() {
    echo ""
    echo -e "${BOLD}${BLUE}══════════════════════════════════════${RESET}"
    echo -e "${BOLD}${BLUE}  📊 服务状态 / Service Status${RESET}"
    echo -e "${BOLD}${BLUE}══════════════════════════════════════${RESET}"

    check_install
    cd_install
    load_env

    echo ""
    docker compose ps 2>/dev/null || docker ps --filter "name=one-click-ai" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

    echo ""
    echo -e "${BOLD}📌 容器健康状态 / Container Health:${RESET}"
    for container in one-click-ai-ollama one-click-ai-webui one-click-ai-nginx; do
        local status
        status=$(docker inspect --format='{{.State.Health.Status}}' "${container}" 2>/dev/null || echo "not found")
        case "${status}" in
            healthy)   echo -e "  ${GREEN}●${RESET} ${container}: ${GREEN}healthy${RESET}" ;;
            unhealthy) echo -e "  ${RED}●${RESET} ${container}: ${RED}unhealthy${RESET}" ;;
            starting)  echo -e "  ${YELLOW}●${RESET} ${container}: ${YELLOW}starting${RESET}" ;;
            *)         echo -e "  ${DIM}●${RESET} ${container}: ${DIM}${status}${RESET}" ;;
        esac
    done

    echo ""
    echo -e "${BOLD}📌 已加载模型 / Loaded Models:${RESET}"
    docker exec one-click-ai-ollama ollama list 2>/dev/null || warn "Ollama 未运行 / Ollama not running"

    echo ""
    echo -e "${BOLD}📌 资源使用 / Resource Usage:${RESET}"
    docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.NetIO}}" \
        one-click-ai-ollama one-click-ai-webui one-click-ai-nginx 2>/dev/null || true

    echo ""
    local domain="${DOMAIN:-localhost}"
    echo -e "${BOLD}📌 访问地址 / Access URL:${RESET} ${CYAN}https://${domain}${RESET}"
    echo ""
}

# =============================================================================
# 启动服务 / Start Services
# =============================================================================
cmd_start() {
    check_install
    cd_install
    load_env
    info "启动所有服务 / Starting all services..."
    docker compose up -d
    success "服务已启动 / Services started"
    sleep 3
    cmd_status
}

# =============================================================================
# 停止服务 / Stop Services
# =============================================================================
cmd_stop() {
    check_install
    cd_install
    load_env
    info "停止所有服务 / Stopping all services..."
    docker compose stop
    success "服务已停止 / Services stopped"
}

# =============================================================================
# 重启服务 / Restart Services
# =============================================================================
cmd_restart() {
    check_install
    cd_install
    load_env

    local service="${1:-}"
    if [[ -n "${service}" ]]; then
        info "重启服务 / Restarting service: ${service}"
        docker compose restart "${service}"
        success "服务 ${service} 已重启 / Service ${service} restarted"
    else
        info "重启所有服务 / Restarting all services..."
        docker compose restart
        success "所有服务已重启 / All services restarted"
    fi
}

# =============================================================================
# 更新 Open-WebUI / Update Open-WebUI
# =============================================================================
cmd_update_webui() {
    check_install
    cd_install
    load_env

    info "更新 Open-WebUI..."
    echo -e "${YELLOW}此操作将短暂中断服务 / This will briefly interrupt service${RESET}"
    read -rp "继续？/ Continue? [y/N]: " confirm
    [[ "${confirm,,}" == "y" ]] || { info "已取消 / Cancelled"; return 0; }

    info "拉取最新镜像 / Pulling latest image..."
    docker compose pull open-webui

    info "重启 WebUI 服务 / Restarting WebUI..."
    docker compose up -d --no-deps open-webui

    success "Open-WebUI 已更新 / Open-WebUI updated"
}

# =============================================================================
# 模型管理 / Model Management
# =============================================================================
cmd_model() {
    local action="${1:-list}"

    check_install

    case "${action}" in
        list|ls)
            echo ""
            echo -e "${BOLD}📋 已安装模型 / Installed Models:${RESET}"
            docker exec one-click-ai-ollama ollama list 2>/dev/null || fatal "Ollama 未运行 / Ollama not running"
            echo ""
            echo -e "${DIM}使用 'ai-manage model pull <模型名>' 下载新模型${RESET}"
            echo -e "${DIM}Use 'ai-manage model pull <model-name>' to download a new model${RESET}"
            ;;
        pull)
            local model_name="${2:-}"
            if [[ -z "${model_name}" ]]; then
                # 显示推荐模型列表
                echo ""
                echo -e "${BOLD}推荐模型 / Recommended Models:${RESET}"
                echo -e "  deepseek-r1:7b    - 推理能力强 / Strong reasoning"
                echo -e "  deepseek-r1:1.5b  - 轻量快速 / Lightweight & fast"
                echo -e "  qwen2.5:7b        - 中文优化 / Chinese optimized"
                echo -e "  qwen2.5:14b       - 更强中文 / Better Chinese"
                echo -e "  llama3.1:8b       - 均衡性能 / Balanced performance"
                echo -e "  gemma2:9b         - 代码能力强 / Strong at code"
                echo -e "  phi3.5:3.8b       - 超轻量 / Ultra lightweight"
                echo ""
                read -rp "请输入模型名 / Enter model name: " model_name
                [[ -z "${model_name}" ]] && { warn "模型名不能为空 / Model name required"; return 1; }
            fi
            info "下载模型 / Pulling model: ${model_name}"
            docker exec -it one-click-ai-ollama ollama pull "${model_name}"
            success "模型 ${model_name} 下载完成 / Model ${model_name} downloaded"
            ;;
        remove|rm|delete)
            local model_name="${2:-}"
            [[ -z "${model_name}" ]] && { error "请指定模型名 / Specify model name"; return 1; }
            echo -e "${YELLOW}确认删除模型 ${model_name}？/ Confirm delete model ${model_name}?${RESET}"
            read -rp "[y/N]: " confirm
            [[ "${confirm,,}" == "y" ]] || { info "已取消 / Cancelled"; return 0; }
            docker exec one-click-ai-ollama ollama rm "${model_name}"
            success "模型 ${model_name} 已删除 / Model ${model_name} deleted"
            ;;
        run)
            local model_name="${2:-}"
            [[ -z "${model_name}" ]] && { error "请指定模型名 / Specify model name"; return 1; }
            info "启动模型交互（终端模式）/ Starting model interaction (terminal mode)"
            docker exec -it one-click-ai-ollama ollama run "${model_name}"
            ;;
        *)
            error "未知子命令 / Unknown subcommand: ${action}"
            echo "用法 / Usage: ai-manage model [list|pull|remove|run] [model-name]"
            ;;
    esac
}

# =============================================================================
# 更新 SSL 证书 / Renew SSL Certificate
# =============================================================================
cmd_ssl() {
    local action="${1:-status}"

    case "${action}" in
        status)
            load_env
            local domain="${DOMAIN:-}"
            if [[ -z "${domain}" ]]; then
                fatal "未找到域名配置 / Domain not configured"
            fi
            if [[ -f "${INSTALL_DIR}/ssl/fullchain.pem" ]]; then
                echo -e "${BOLD}SSL 证书信息 / Certificate Info:${RESET}"
                openssl x509 -in "${INSTALL_DIR}/ssl/fullchain.pem" -noout -subject -dates 2>/dev/null
            else
                warn "SSL 证书文件不存在 / SSL certificate file not found"
            fi
            ;;
        renew)
            load_env
            local domain="${DOMAIN:-}"
            info "更新 SSL 证书 / Renewing SSL certificate for: ${domain}"
            if [[ -f "${ACME_HOME:-/root/.acme.sh}/acme.sh" ]]; then
                "${ACME_HOME:-/root/.acme.sh}/acme.sh" --renew -d "${domain}" --ecc --force
                success "证书已更新 / Certificate renewed"
                # 重载 Nginx
                docker exec one-click-ai-nginx nginx -s reload 2>/dev/null || true
            else
                fatal "acme.sh 未安装 / acme.sh not installed"
            fi
            ;;
        *)
            echo "用法 / Usage: ai-manage ssl [status|renew]"
            ;;
    esac
}

# =============================================================================
# 查看日志 / View Logs
# =============================================================================
cmd_logs() {
    local service="${1:-}"
    local lines="${2:-100}"

    check_install
    cd_install
    load_env

    if [[ -n "${service}" ]]; then
        case "${service}" in
            ollama|webui|nginx)
                info "查看 ${service} 日志 / Viewing ${service} logs (last ${lines} lines)"
                docker compose logs --tail="${lines}" -f "${service}" 2>/dev/null || \
                    docker logs --tail="${lines}" -f "one-click-ai-${service}"
                ;;
            install)
                tail -n "${lines}" /var/log/one-click-ai-install.log 2>/dev/null || \
                    warn "安装日志不存在 / Install log not found"
                ;;
            nginx-access)
                tail -n "${lines}" /var/log/nginx/*-access.log 2>/dev/null || warn "Nginx访问日志不存在"
                ;;
            nginx-error)
                tail -n "${lines}" /var/log/nginx/*-error.log 2>/dev/null || warn "Nginx错误日志不存在"
                ;;
            *)
                error "未知服务 / Unknown service: ${service}"
                echo "可用 / Available: ollama, webui, nginx, install, nginx-access, nginx-error"
                ;;
        esac
    else
        info "查看所有服务日志 / Viewing all service logs (last ${lines} lines each)"
        docker compose logs --tail="${lines}" -f
    fi
}

# =============================================================================
# 备份配置 / Backup Configuration
# =============================================================================
cmd_backup() {
    check_install
    load_env

    local timestamp
    timestamp=$(date '+%Y%m%d_%H%M%S')
    local backup_name="one-click-ai-backup-${timestamp}"
    local backup_path="${BACKUP_DIR}/${backup_name}"

    mkdir -p "${BACKUP_DIR}"
    mkdir -p "${backup_path}"

    info "开始备份 / Starting backup to: ${backup_path}"

    # 备份配置文件
    cp -r "${INSTALL_DIR}/.env" "${backup_path}/" 2>/dev/null || true
    cp -r "${INSTALL_DIR}/docker-compose.yml" "${backup_path}/" 2>/dev/null || true
    cp -r /etc/nginx/conf.d/one-click-ai.conf "${backup_path}/" 2>/dev/null || true

    # 备份SSL证书（不备份私钥到外部，仅备份到本机）
    mkdir -p "${backup_path}/ssl"
    cp "${INSTALL_DIR}/ssl/"*.pem "${backup_path}/ssl/" 2>/dev/null || true

    # 备份WebUI数据（SQLite数据库等）
    info "备份 WebUI 数据 / Backing up WebUI data..."
    if docker exec one-click-ai-webui test -d /app/backend/data 2>/dev/null; then
        docker exec one-click-ai-webui tar czf - /app/backend/data 2>/dev/null > \
            "${backup_path}/webui-data.tar.gz" || warn "WebUI数据备份失败 / WebUI data backup failed"
    fi

    # 创建压缩包
    tar czf "${BACKUP_DIR}/${backup_name}.tar.gz" -C "${BACKUP_DIR}" "${backup_name}"
    rm -rf "${backup_path}"

    success "备份完成 / Backup completed: ${BACKUP_DIR}/${backup_name}.tar.gz"
    info "备份文件大小 / Backup size: $(du -sh "${BACKUP_DIR}/${backup_name}.tar.gz" | cut -f1)"

    # 保留最近5个备份
    local backup_count
    backup_count=$(ls "${BACKUP_DIR}"/one-click-ai-backup-*.tar.gz 2>/dev/null | wc -l)
    if [[ "${backup_count}" -gt 5 ]]; then
        info "清理旧备份（保留最近5个）/ Cleaning old backups (keeping last 5)"
        ls -t "${BACKUP_DIR}"/one-click-ai-backup-*.tar.gz | tail -n +6 | xargs rm -f
    fi
}

# =============================================================================
# 完全卸载 / Full Uninstall
# =============================================================================
cmd_uninstall() {
    echo ""
    echo -e "${RED}${BOLD}⚠️  警告 / WARNING: 此操作将完全删除 one-click-ai 及所有数据！${RESET}"
    echo -e "${RED}${BOLD}⚠️  This will PERMANENTLY delete one-click-ai and ALL data!${RESET}"
    echo ""
    echo -e "${YELLOW}包括以下内容 / Including:${RESET}"
    echo "  - 所有 Docker 容器和镜像 / All Docker containers and images"
    echo "  - 所有 AI 模型数据 / All AI model data"
    echo "  - Open-WebUI 聊天记录 / Open-WebUI chat history"
    echo "  - SSL 证书 / SSL certificates"
    echo "  - Nginx 配置 / Nginx configuration"
    echo ""

    read -rp "请输入 'DELETE' 确认卸载 / Type 'DELETE' to confirm: " confirm
    if [[ "${confirm}" != "DELETE" ]]; then
        info "已取消卸载 / Uninstall cancelled"
        return 0
    fi

    warn "执行卸载 / Executing uninstall..."

    # 停止并删除容器
    if [[ -f "${COMPOSE_FILE}" ]]; then
        cd "${INSTALL_DIR}"
        docker compose down -v --remove-orphans 2>/dev/null || true
    fi

    # 删除镜像（可选）
    echo -e "${YELLOW}是否同时删除 Docker 镜像？/ Delete Docker images too? (y/n)${RESET}"
    read -rp "[y/N]: " del_images
    if [[ "${del_images,,}" == "y" ]]; then
        docker rmi ollama/ollama:latest 2>/dev/null || true
        docker rmi ghcr.io/open-webui/open-webui:main 2>/dev/null || true
        docker rmi nginx:alpine 2>/dev/null || true
    fi

    # 删除Nginx配置
    rm -f /etc/nginx/conf.d/one-click-ai.conf
    # 重载Nginx（如果还在运行）
    nginx -s reload 2>/dev/null || true

    # 删除acme.sh定时任务和证书
    if [[ -f "/root/.acme.sh/acme.sh" ]]; then
        load_env
        /root/.acme.sh/acme.sh --remove -d "${DOMAIN:-}" --ecc 2>/dev/null || true
    fi

    # 删除管理命令
    rm -f /usr/local/bin/ai-manage

    # 删除安装目录
    echo -e "${YELLOW}删除安装目录 ${INSTALL_DIR}？/ Delete install dir ${INSTALL_DIR}? (y/n)${RESET}"
    read -rp "[y/N]: " del_dir
    if [[ "${del_dir,,}" == "y" ]]; then
        rm -rf "${INSTALL_DIR}"
        success "安装目录已删除 / Install directory deleted"
    fi

    success "one-click-ai 已完全卸载 / one-click-ai fully uninstalled"
}

# =============================================================================
# 系统信息 / System Info
# =============================================================================
cmd_info() {
    echo ""
    echo -e "${BOLD}${BLUE}══════════════════════════════════════${RESET}"
    echo -e "${BOLD}${BLUE}  🖥️  系统信息 / System Info${RESET}"
    echo -e "${BOLD}${BLUE}══════════════════════════════════════${RESET}"
    echo ""

    # 加载配置
    if [[ -f "${ENV_FILE}" ]]; then
        load_env
        echo -e "${BOLD}域名 / Domain:${RESET} ${DOMAIN:-N/A}"
        echo -e "${BOLD}WebUI端口 / WebUI Port:${RESET} ${WEBUI_PORT:-3000}"
        echo -e "${BOLD}Ollama端口 / Ollama Port:${RESET} ${OLLAMA_PORT:-11434}"
        echo -e "${BOLD}GPU模式 / GPU Mode:${RESET} ${ENABLE_GPU:-n}"
    fi

    echo ""
    echo -e "${BOLD}操作系统 / OS:${RESET} $(cat /etc/os-release | grep PRETTY_NAME | cut -d= -f2 | tr -d '"')"
    echo -e "${BOLD}内核 / Kernel:${RESET} $(uname -r)"
    echo -e "${BOLD}架构 / Arch:${RESET} $(uname -m)"
    echo -e "${BOLD}磁盘使用 / Disk:${RESET} $(df -h / | awk 'NR==2 {print $3"/"$2" ("$5" used)"}')"
    echo -e "${BOLD}内存使用 / RAM:${RESET} $(free -h | awk '/Mem:/ {print $3"/"$2}')"
    echo ""

    echo -e "${BOLD}Docker版本 / Docker:${RESET} $(docker --version 2>/dev/null || echo 'N/A')"
    echo -e "${BOLD}Docker Compose:${RESET} $(docker compose version 2>/dev/null || echo 'N/A')"
    echo ""

    # GPU信息
    if command -v nvidia-smi &>/dev/null; then
        echo -e "${BOLD}GPU信息 / GPU:${RESET}"
        nvidia-smi --query-gpu=name,memory.total,memory.used,temperature.gpu \
            --format=csv,noheader 2>/dev/null | while IFS=, read -r name mem_total mem_used temp; do
            echo "  ${name}: ${mem_used}/${mem_total} | ${temp}°C"
        done
    fi
    echo ""
}

# =============================================================================
# 显示帮助 / Show Help
# =============================================================================
show_help() {
    echo ""
    echo -e "${BOLD}${CYAN}one-click-ai 管理工具 / Management Tool${RESET}"
    echo ""
    echo -e "${BOLD}用法 / Usage:${RESET} ai-manage <命令> [参数]"
    echo ""
    echo -e "${BOLD}可用命令 / Available Commands:${RESET}"
    echo ""
    echo -e "  ${GREEN}status${RESET}                  查看服务状态 / View service status"
    echo -e "  ${GREEN}start${RESET}                   启动所有服务 / Start all services"
    echo -e "  ${GREEN}stop${RESET}                    停止所有服务 / Stop all services"
    echo -e "  ${GREEN}restart${RESET} [service]       重启服务 / Restart service(s)"
    echo ""
    echo -e "  ${GREEN}model list${RESET}              列出已安装模型 / List installed models"
    echo -e "  ${GREEN}model pull${RESET} <name>       下载模型 / Pull model"
    echo -e "  ${GREEN}model remove${RESET} <name>     删除模型 / Remove model"
    echo -e "  ${GREEN}model run${RESET} <name>        终端运行模型 / Run model in terminal"
    echo ""
    echo -e "  ${GREEN}update-webui${RESET}            更新 Open-WebUI / Update Open-WebUI"
    echo -e "  ${GREEN}ssl status${RESET}              查看SSL证书 / View SSL certificate"
    echo -e "  ${GREEN}ssl renew${RESET}               更新SSL证书 / Renew SSL certificate"
    echo ""
    echo -e "  ${GREEN}logs${RESET} [service] [lines]  查看日志 / View logs"
    echo -e "  ${GREEN}backup${RESET}                  备份配置和数据 / Backup config & data"
    echo -e "  ${GREEN}info${RESET}                    显示系统信息 / Show system info"
    echo -e "  ${GREEN}uninstall${RESET}               完全卸载 / Full uninstall"
    echo -e "  ${GREEN}help${RESET}                    显示此帮助 / Show this help"
    echo ""
    echo -e "${DIM}示例 / Examples:${RESET}"
    echo "  ai-manage status"
    echo "  ai-manage model pull qwen2.5:7b"
    echo "  ai-manage logs webui 200"
    echo "  ai-manage restart nginx"
    echo ""
}

# =============================================================================
# 主函数 / Main
# =============================================================================
main() {
    local cmd="${1:-help}"
    shift || true

    # 大多数命令需要root权限
    case "${cmd}" in
        help|--help|-h) show_help; exit 0 ;;
    esac

    check_root

    case "${cmd}" in
        status)         cmd_status "$@" ;;
        start)          cmd_start "$@" ;;
        stop)           cmd_stop "$@" ;;
        restart)        cmd_restart "$@" ;;
        update-webui)   cmd_update_webui "$@" ;;
        model)          cmd_model "$@" ;;
        ssl)            cmd_ssl "$@" ;;
        logs)           cmd_logs "$@" ;;
        backup)         cmd_backup "$@" ;;
        info)           cmd_info "$@" ;;
        uninstall)      cmd_uninstall "$@" ;;
        *)
            error "未知命令 / Unknown command: ${cmd}"
            show_help
            exit 1
            ;;
    esac
}

main "$@"
