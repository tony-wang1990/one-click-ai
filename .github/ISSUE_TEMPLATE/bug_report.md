---
name: 🐛 Bug 报告 / Bug Report
about: 报告一个问题帮助我们改进 / Report a problem to help us improve
title: '[Bug] '
labels: ['bug', 'needs-triage']
assignees: ''

---

<!-- 
感谢您提交 Bug 报告！请尽量填写以下信息，这将帮助我们更快定位和修复问题。
Thank you for submitting a bug report! Please fill in as much information as possible to help us fix the issue faster.
-->

## 🐛 问题描述 / Bug Description

<!-- 简洁清晰地描述这个 Bug / A clear and concise description of the bug -->

**中文描述:**


**English Description:**


---

## 🔄 复现步骤 / Steps to Reproduce

<!-- 提供复现步骤，让我们能够重现此问题 / Steps to reproduce the behavior -->

1. 执行命令 / Run command: `...`
2. 点击 / Click on: `...`
3. 看到 / See: `...`

---

## ✅ 预期行为 / Expected Behavior

<!-- 描述您预期应该发生什么 / What you expected to happen -->


---

## ❌ 实际行为 / Actual Behavior

<!-- 描述实际发生了什么 / What actually happened -->


---

## 📋 环境信息 / Environment Info

<!-- 请填写以下信息，可通过 `ai-manage info` 命令获取 / Run `ai-manage info` to get this info -->

| 项目 / Item | 值 / Value |
|---|---|
| **操作系统 / OS** | Ubuntu 22.04 / Debian 12 / CentOS 9 |
| **系统架构 / Arch** | x86_64 / arm64 |
| **内存 / RAM** | 8GB |
| **磁盘剩余 / Disk Free** | 50GB |
| **GPU** | NVIDIA RTX 3080 / 无GPU/No GPU |
| **Docker 版本 / Docker Version** | 24.0.x |
| **one-click-ai 版本 / Version** | v1.0.0 |
| **安装方式 / Install Method** | 一键安装/Quick install / 手动/Manual |

---

## 📄 错误日志 / Error Logs

<!-- 
粘贴相关日志，可通过以下命令获取：
Paste relevant logs, run these commands to get them:

  查看安装日志 / Install log:
  cat /var/log/one-click-ai-install.log | tail -50

  查看服务日志 / Service logs:
  ai-manage logs webui 50
  ai-manage logs ollama 50
  ai-manage logs nginx 50
-->

<details>
<summary>安装日志 / Install Log</summary>

```
粘贴日志内容 / Paste log content here
```

</details>

<details>
<summary>服务日志 / Service Logs</summary>

```
粘贴日志内容 / Paste log content here
```

</details>

---

## 🖼️ 截图 / Screenshots

<!-- 如果适用，添加截图来帮助解释问题 / Add screenshots if applicable -->


---

## 🔧 已尝试的解决方案 / Solutions Already Tried

<!-- 描述您已经尝试过的解决方法 / Describe what you've already tried -->

- [ ] 重启服务 / Restart services: `ai-manage restart`
- [ ] 检查Docker状态 / Check Docker: `docker ps -a`
- [ ] 查看日志 / Check logs: `ai-manage logs`
- [ ] 搜索已有Issue / Search existing issues
- [ ] 其他 / Other: ...

---

## 💡 附加信息 / Additional Context

<!-- 添加任何其他有助于解决问题的上下文信息 / Any other context about the problem -->


---

<!-- 
提交前请确认 / Before submitting, please confirm:
- [ ] 我已搜索过现有 Issues，没有重复 / I've searched existing issues for duplicates
- [ ] 我已阅读 README 中的常见问题 FAQ / I've read the FAQ in README
- [ ] 我提供了完整的错误日志 / I've provided complete error logs
-->
