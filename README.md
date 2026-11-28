# one-click-ai

> 一条命令，在 Linux VPS 上部署自托管 AI 助手全家桶：Ollama + Open-WebUI + Nginx + Let's Encrypt。
>
> One command to deploy a self-hosted AI assistant suite (Ollama + Open-WebUI + Nginx + Let's Encrypt) on a Linux VPS.

[![GitHub Stars](https://img.shields.io/github/stars/tony-wang1990/one-click-ai?style=for-the-badge&logo=github)](https://github.com/tony-wang1990/one-click-ai/stargazers)
[![GitHub Forks](https://img.shields.io/github/forks/tony-wang1990/one-click-ai?style=for-the-badge&logo=github)](https://github.com/tony-wang1990/one-click-ai/network)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg?style=for-the-badge)](LICENSE)
[![CI](https://img.shields.io/github/actions/workflow/status/tony-wang1990/one-click-ai/test.yml?style=for-the-badge&label=CI&logo=github-actions)](https://github.com/tony-wang1990/one-click-ai/actions)
[![Last Commit](https://img.shields.io/github/last-commit/tony-wang1990/one-click-ai?style=for-the-badge)](https://github.com/tony-wang1990/one-click-ai/commits/main)

[中文](#-中文文档) · [English](#-english-documentation) · [问题反馈](https://github.com/tony-wang1990/one-click-ai/issues)

---

# 🇨🇳 中文文档

## 📖 项目简介

**one-click-ai** 是一键部署脚本，在自己的服务器上跑一套完整的私有 AI 助手：开源大模型推理 + 类 ChatGPT 的 Web 界面 + 域名 + HTTPS，数据不出自己的服务器。

### 组件

| 组件 | 版本 | 作用 |
|------|------|------|
| 🦙 [Ollama](https://ollama.ai) | Latest | 模型推理引擎，支持几十种开源模型 |
| 🌐 [Open-WebUI](https://github.com/open-webui/open-webui) | Latest | 类 ChatGPT 的 Web 界面 |
| 🔀 [Nginx](https://nginx.org) | 1.25 (alpine) | 反向代理、SSL 终止、WebSocket 支持 |
| 🔐 [Let's Encrypt](https://letsencrypt.org) | — | 免费 HTTPS 证书，自动续期 |
| 🐳 [Docker](https://docker.com) | 24+ | 容器化部署 |

## ✨ 功能特性

- **一键部署**：一条命令完成安装，全程交互式引导
- **自动 HTTPS**：自动申请 Let's Encrypt 证书，自动续期
- **多模型支持**：DeepSeek-R1、Qwen2.5、Llama3.1、Gemma2 等
- **GPU 加速**：自动检测 NVIDIA GPU，支持 GPU 推理
- **流式输出**：完整 WebSocket / SSE 支持，AI 回复实时流式显示
- **文档问答**：上传 PDF、Word 等文档，与 AI 对话分析（RAG）
- **安全加固**：Nginx 安全响应头、Ollama 与 WebUI 仅监听本地、防火墙自动配置
- **管理命令**：内置 `ai-manage`，状态、模型、备份、SSL 一键完成
- **中英双语**：脚本输出与错误提示均为中英双语
- **数据持久化**：Docker Volume 挂载，重启后数据不丢失

## 📋 系统要求

| 要求 | 最低配置 | 推荐配置 |
|------|----------|----------|
| 操作系统 | Ubuntu 20.04 / Debian 11 | Ubuntu 22.04 / Debian 12 |
| CPU | 2 核心 | 4+ 核心 |
| 内存 | 4 GB（仅够跑 1.5B 模型） | 8+ GB（7B 模型）/ 16+ GB（14B 模型） |
| 磁盘 | 20 GB 可用空间 | 50+ GB（模型文件较大） |
| 网络 | 能访问 Docker Hub、Ollama 仓库、Let's Encrypt | 带宽越大越好 |
| 域名 | 必须（A 记录指向 VPS IP，否则只能用自签证书） | — |
| 端口 | 80、443 未被占用 | — |
| 初始化系统 | systemd | — |

支持的操作系统：Ubuntu 20.04 / 22.04 / 24.04、Debian 11 / 12、CentOS 8 / 9 Stream、Rocky Linux 8 / 9、AlmaLinux 8 / 9（x86_64 / ARM64）。

> 模型存储说明：一个 7B 模型约占 4–5 GB 磁盘。安装本身一条命令即可完成，总耗时取决于网速与所选模型大小（下载模型可能需要十几分钟甚至更久）。

### ⚠️ 部署限制（请先确认你的机器符合条件）

**不是任何一台机器都能部署。** 以下情况无法正常运行，请勿尝试：

- **内存不足**：1–2 GB 内存的 VPS（如 1 GB 的低价年付 VPS）**无法运行**，Ollama 启动即会内存不足。4 GB 内存**只能**跑 `deepseek-r1:1.5b`（约需 3 GB）；7B 模型约需 7 GB、8B/9B 约需 8 GB、14B 约需 12 GB，内存不够时安装器会警告，强行安装会在加载模型时 OOM 崩溃。
- **没有 Docker 运行环境**：本项目依赖 Docker 的桥接网络（需要 `NET_ADMIN` 权限创建网桥与 iptables 规则）。在受限容器/沙箱环境（如某些云端 IDE、无 NET_ADMIN 权限的容器）里 Docker 守护进程无法启动，**无法部署**。必须是一台能正常运行 Docker 的独立主机或 VPS，且使用 systemd。
- **无公网 IP / 无域名**：没有解析到本机的域名时，只能生成自签名证书，浏览器会显示安全警告；Let's Encrypt 证书需要域名 A 记录指向服务器 IP 且 80 端口可从公网访问。
- **CPU 推理较慢**：无 GPU 时大模型推理速度慢，7B 以上模型在低配 CPU 上回答可能需要数十秒；低配机器请只选 1.5B 模型。

如果你的机器是 1 GB 内存的超低价 VPS，或在受限容器里，请不要安装本项目——它不是为那种环境设计的。

## 🚀 快速开始

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/tony-wang1990/one-click-ai/main/install.sh)
```

或使用 wget：

```bash
bash <(wget -qO- https://raw.githubusercontent.com/tony-wang1990/one-click-ai/main/install.sh)
```

安装过程会引导你输入域名、邮箱，并选择要安装的 AI 模型。

## 📖 安装步骤

1. **准备 VPS**：一台能访问公网的 Linux 服务器，推荐 Ubuntu 22.04。
2. **解析域名**：将域名 A 记录指向 VPS 的 IP 地址。
3. **确认端口**：确保 80 和 443 端口未被占用（`ss -tlnp | grep -E ':(80|443) '`）。
4. **以 root 执行安装**：`sudo -i` 后运行上面的一键命令，按提示填写域名、邮箱并选择模型。
5. **首次访问**：打开 `https://你的域名`，点击「Sign up」注册管理员账号（第一个注册的账号即为管理员），在界面左上角选择已下载的模型，开始对话。

安装完成后会显示访问地址与常用管理命令。安装日志位于 `/var/log/one-click-ai-install.log`，安装目录为 `/opt/one-click-ai`。

## 🤖 支持的 AI 模型

安装后可随时用 `ai-manage model pull <模型名>` 添加更多模型。

| 模型 | 参数量 | 适合场景 | 显存需求 | 磁盘占用 |
|------|--------|----------|----------|----------|
| **deepseek-r1:1.5b** | 1.5B | 低配 VPS、快速响应 | ~1 GB | ~1.1 GB |
| **deepseek-r1:7b** | 7B | 推理、数学、编程 | ~5 GB | ~4.1 GB |
| **deepseek-r1:14b** | 14B | 高质量推理 | ~10 GB | ~8.1 GB |
| **qwen2.5:7b** | 7B | 中文对话、写作 | ~5 GB | ~4.4 GB |
| **qwen2.5:14b** | 14B | 高质量中文 | ~10 GB | ~8.2 GB |
| **llama3.1:8b** | 8B | 英文对话、通用 | ~6 GB | ~4.7 GB |
| **gemma2:9b** | 9B | 代码生成、分析 | ~6 GB | ~5.4 GB |
| **phi3.5:3.8b** | 3.8B | 轻量级、效率高 | ~3 GB | ~2.2 GB |

推荐组合：低配 VPS（4 GB 内存）选 `deepseek-r1:1.5b` 或 `phi3.5:3.8b`；标配 VPS（8 GB 内存）选 `qwen2.5:7b` 或 `deepseek-r1:7b`；高配 VPS（16 GB 以上内存或 GPU）选 `qwen2.5:14b` 或 `deepseek-r1:14b`。

## ⚙️ 配置说明

所有配置项在 `/opt/one-click-ai/.env` 文件中，修改后重启服务生效（`ai-manage restart`）。

| 配置项 | 说明 |
|--------|------|
| `DOMAIN` | 你的域名（必填） |
| `EMAIL` | SSL 证书邮箱（必填） |
| `WEBUI_SECRET_KEY` | WebUI 密钥，安装时自动生成随机值，请勿泄露 |
| `ENABLE_GPU` | 是否启用 GPU（`y`/`n`） |
| `ENABLE_SIGNUP` | 是否允许新用户注册 |
| `TZ` | 时区，默认 `Asia/Shanghai` |

## 🔧 管理命令

安装完成后，系统会创建 `ai-manage` 命令：

```bash
ai-manage status                    # 查看所有服务状态
ai-manage start / stop / restart    # 启动 / 停止 / 重启服务
ai-manage model list                # 列出已安装模型
ai-manage model pull qwen2.5:7b     # 下载新模型
ai-manage model remove llama3.1:8b  # 删除模型
ai-manage logs [service] [lines]    # 查看日志，如 ai-manage logs webui 100
ai-manage update-webui              # 更新 Open-WebUI
ai-manage ssl status / renew        # 查看 / 手动续期 SSL 证书
ai-manage backup                    # 备份配置与数据
ai-manage info                      # 查看系统信息
ai-manage uninstall                 # 完全卸载（需二次确认）
```

## 🔄 更新升级

```bash
ai-manage update-webui              # 更新 Open-WebUI

# 更新 Ollama
docker pull ollama/ollama:latest
docker compose -f /opt/one-click-ai/docker-compose.yml up -d ollama

# 更新安装脚本
cd /opt/one-click-ai
wget -O install.sh https://raw.githubusercontent.com/tony-wang1990/one-click-ai/main/install.sh
wget -O manage.sh https://raw.githubusercontent.com/tony-wang1990/one-click-ai/main/manage.sh
chmod +x install.sh manage.sh
```

## ❓ 常见问题

<details>
<summary><b>安装后访问显示 502 Bad Gateway？</b></summary>

Open-WebUI 首次启动需要初始化，约需 1–3 分钟。等待后重试，或查看启动状态：`ai-manage logs webui 50`、`ai-manage status`。
</details>

<details>
<summary><b>SSL 证书申请失败，提示 DNS 解析不正确？</b></summary>

域名 DNS 未正确解析到本服务器 IP，或 DNS 传播需要时间。检查解析（`dig +short 你的域名`）与本机 IP（`curl -s https://api.ipify.org`）是否一致，确认后重新申请：`ai-manage ssl renew`。
</details>

<details>
<summary><b>模型响应很慢？</b></summary>

没有 GPU 时 CPU 推理较慢，属于正常现象；模型参数量太大超出内存也会变慢。换更小的模型（如 `ai-manage model pull deepseek-r1:1.5b`），有 NVIDIA GPU 可重新安装并启用 GPU 加速，或增加 VPS 内存。
</details>

<details>
<summary><b>忘记了 Open-WebUI 管理员密码怎么办？</b></summary>

Open-WebUI 不支持直接重置密码。办法之一是删除数据库后重新注册（会丢失所有对话记录）：

```bash
docker exec -it one-click-ai-webui bash
# 找到数据库文件后删除并重启容器
# rm /app/backend/data/webui.db
# docker restart one-click-ai-webui
```
</details>

<details>
<summary><b>如何只更新某一个容器？</b></summary>

```bash
ai-manage restart webui
# 或
cd /opt/one-click-ai
docker compose up -d --no-deps open-webui
```
</details>

<details>
<summary><b>内网其他设备也能访问吗？</b></summary>

可以。只要内网设备能访问到服务器 IP（或在同一局域网），通过域名访问即可；没有域名时可在内网设备的 hosts 文件里手动配置域名解析。
</details>

## 🤝 贡献指南

欢迎提交 Issue 和 Pull Request：

1. Fork 本仓库
2. 创建功能分支：`git checkout -b feat/amazing-feature`
3. 提交更改：`git commit -m 'feat: add some amazing feature'`
4. 推送分支并提交 Pull Request

贡献前请注意：Shell 脚本须通过 `shellcheck` 检查；新功能需同步更新 README；保持中英双语的写作风格。

## 📄 License

本项目基于 [MIT License](LICENSE) 开源。

---

# 🌍 English Documentation

## 📖 Introduction

**one-click-ai** deploys a complete private AI assistant suite on your own server: open-source LLM inference plus a ChatGPT-like web interface, with a custom domain and HTTPS. Your data never leaves your server.

| Component | Version | Role |
|-----------|---------|------|
| 🦙 [Ollama](https://ollama.ai) | Latest | LLM inference engine |
| 🌐 [Open-WebUI](https://github.com/open-webui/open-webui) | Latest | ChatGPT-like web interface |
| 🔀 [Nginx](https://nginx.org) | 1.25 (alpine) | Reverse proxy, SSL termination, WebSocket support |
| 🔐 [Let's Encrypt](https://letsencrypt.org) | — | Free HTTPS certificates with auto-renewal |
| 🐳 [Docker](https://docker.com) | 24+ | Containerized deployment |

## 📋 System Requirements

| Requirement | Minimum | Recommended |
|-------------|---------|-------------|
| OS | Ubuntu 20.04 / Debian 11 | Ubuntu 22.04 / Debian 12 |
| CPU | 2 cores | 4+ cores |
| RAM | 4 GB (only enough for the 1.5B model) | 8+ GB (7B models) / 16+ GB (14B models) |
| Disk | 20 GB free space | 50+ GB (models are large) |
| Network | Docker Hub, Ollama registry, Let's Encrypt reachable | Higher bandwidth preferred |
| Domain | Required (A record pointing to the VPS IP, otherwise self-signed cert only) | — |
| Ports | 80 and 443 must be free | — |
| Init system | systemd | — |

Supported OS: Ubuntu 20.04 / 22.04 / 24.04, Debian 11 / 12, CentOS 8 / 9 Stream, Rocky Linux 8 / 9, AlmaLinux 8 / 9 (x86_64 / ARM64).

### ⚠️ Deployment Limitations (check before installing)

**Not every machine can run this.** The following setups will not work — please do not try:

- **Not enough RAM**: A 1–2 GB VPS (e.g. a cheap $10/yr 1 GB VPS) **cannot run this** — Ollama will run out of memory on start. 4 GB RAM can **only** run `deepseek-r1:1.5b` (~3 GB total). 7B models need ~7 GB, 8B/9B ~8 GB, 14B ~12 GB in total; the installer warns when RAM is insufficient, and forcing a large model will crash with OOM while loading.
- **No working Docker environment**: This project relies on Docker bridge networking (needs `NET_ADMIN` to create bridges and iptables rules). It will **not deploy** inside restricted containers/sandboxes without `NET_ADMIN` (e.g. some cloud IDEs or container-based dev environments). You need a dedicated host or VPS that can run Docker normally, with systemd.
- **No public IP / no domain**: Without a domain resolving to the server, only a self-signed certificate is issued and browsers will show a security warning. A Let's Encrypt certificate requires the domain's A record to point at the server IP with port 80 reachable from the internet.
- **Slow CPU inference**: Without a GPU, large models are slow on CPU; 7B+ models on a low-end CPU can take tens of seconds per reply. On low-end machines, use only the 1.5B model.

If your machine is a 1 GB ultra-budget VPS or a restricted container, do not install this project — it is not designed for that environment.

## 🚀 Quick Start

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/tony-wang1990/one-click-ai/main/install.sh)
```

Or with wget:

```bash
bash <(wget -qO- https://raw.githubusercontent.com/tony-wang1990/one-click-ai/main/install.sh)
```

The installer interactively asks for your domain, email (for SSL notifications), and which AI models to install. Total time depends on network speed and model size — downloading models can take a while.

## 🤖 Supported AI Models

| Model | Params | Best For | VRAM | Disk |
|-------|--------|----------|------|------|
| **deepseek-r1:1.5b** | 1.5B | Low-end VPS, fast responses | ~1 GB | ~1.1 GB |
| **deepseek-r1:7b** | 7B | Reasoning, math, coding | ~5 GB | ~4.1 GB |
| **deepseek-r1:14b** | 14B | High-quality reasoning | ~10 GB | ~8.1 GB |
| **qwen2.5:7b** | 7B | Chinese conversation, writing | ~5 GB | ~4.4 GB |
| **qwen2.5:14b** | 14B | High-quality Chinese | ~10 GB | ~8.2 GB |
| **llama3.1:8b** | 8B | English chat, general purpose | ~6 GB | ~4.7 GB |
| **gemma2:9b** | 9B | Code generation, analysis | ~6 GB | ~5.4 GB |
| **phi3.5:3.8b** | 3.8B | Lightweight, efficient | ~3 GB | ~2.2 GB |

Add more models anytime: `ai-manage model pull <model-name>`.

## 🔧 Management Commands

```bash
ai-manage status                     # View all service status
ai-manage start / stop / restart     # Start/stop/restart services
ai-manage model list                 # List installed models
ai-manage model pull qwen2.5:7b     # Download a new model
ai-manage model remove llama3.1:8b  # Remove a model
ai-manage logs [service] [lines]     # View logs
ai-manage update-webui               # Update Open-WebUI
ai-manage ssl status / renew         # SSL certificate management
ai-manage backup                     # Backup config and data
ai-manage info                       # Show system info
ai-manage uninstall                  # Full uninstall
```

Configuration lives in `/opt/one-click-ai/.env`; restart services after editing (`ai-manage restart`).

## ❓ FAQ

**502 Bad Gateway after installation?**
> Open-WebUI takes 1–3 minutes to initialize on first start. Wait and retry, or check `ai-manage logs webui 50`.

**SSL certificate request failed?**
> Ensure your domain's DNS A record points to this server's IP. DNS propagation can take minutes to hours.

**Slow model responses?**
> Without a GPU, CPU inference is slower. Try a smaller model such as `deepseek-r1:1.5b`, or upgrade your VPS.

**Forgot the WebUI admin password?**
> WebUI has no direct password reset. Deleting the SQLite database and re-registering works, but loses chat history.

## 🤝 Contributing

1. Fork this repository
2. Create a feature branch: `git checkout -b feat/amazing-feature`
3. Commit changes: `git commit -m 'feat: add some amazing feature'`
4. Push and create a Pull Request

Shell scripts must pass `shellcheck`; keep documentation bilingual.

## 📄 License

This project is licensed under the [MIT License](LICENSE).

---

<div align="center">

**如果这个项目对你有帮助，请给个 Star ⭐ | If this helped you, please give a Star ⭐**

</div>
