# 🚀 Knock Jenkins - Jenkins 最佳实践探索

<p align="center">
  <img src="https://www.jenkins.io/images/logos/jenkins/jenkins.svg" width="120" alt="Jenkins Logo">
</p>

> 全方位探索 Jenkins 的使用与最佳实践，为 10 人左右的开发团队提供完整的 CI/CD 解决方案。

## 📋 项目概述

本项目旨在深入解读 Jenkins 官方文档，结合 GitLab 等开发运维工具，构建一套适合中小团队的 Jenkins 线上使用方案。

### 🎯 核心目标

- **多平台安装**: Windows、Linux 脚本化安装，Docker 容器化部署
- **权限管理**: 完整的账户设置与权限控制方案
- **CI/CD 模板**: 覆盖前后端主流技术栈的流水线模板
- **团队协作**: 适合 10 人左右团队的最佳实践

## 📁 项目结构

```
knock-jenkins/
├── install/                    # 安装脚本
│   ├── windows/               # Windows 安装方案
│   ├── linux/                 # Linux 安装方案
│   └── docker/                # Docker 部署方案
├── config/                     # 配置模板
│   ├── jenkins/               # Jenkins 核心配置
│   ├── security/              # 安全与权限配置
│   └── plugins/               # 插件配置
├── pipelines/                  # CI/CD 流水线模板
│   ├── frontend/              # 前端项目模板
│   │   └── react/            # React 项目
│   ├── backend/               # 后端项目模板
│   │   ├── nestjs/           # NestJS 项目
│   │   └── springboot/       # SpringBoot 项目
│   └── shared/                # 共享库
├── integrations/               # 第三方集成
│   ├── gitlab/                # GitLab 集成
│   ├── sonarqube/             # 代码质量检测
│   ├── nexus/                 # 制品仓库
│   └── kubernetes/            # K8s 部署
├── docs/                       # 文档
│   ├── installation/          # 安装指南
│   ├── configuration/         # 配置说明
│   ├── best-practices/        # 最佳实践
│   └── team-guide/            # 团队使用指南
└── examples/                   # 示例项目
    ├── react-demo/            # React 示例
    ├── nestjs-demo/           # NestJS 示例
    └── springboot-demo/       # SpringBoot 示例
```

## 🔧 快速开始

### 环境要求

| 组件 | 最低版本 | 推荐版本 |
|------|---------|---------|
| Jenkins | 2.387+ | 2.426 LTS |
| Java | JDK 11 | JDK 17 |
| Docker | 20.10+ | 24.0+ |
| Git | 2.30+ | 2.40+ |

### 安装方式

#### 🪟 Windows 安装

```powershell
# 使用 PowerShell 脚本安装
.\install\windows\install-jenkins.ps1
```

#### 🐧 Linux 安装

```bash
# Ubuntu/Debian
sudo bash install/linux/install-jenkins-debian.sh

# CentOS/RHEL
sudo bash install/linux/install-jenkins-rhel.sh
```

#### 🐳 Docker 部署（推荐）

```bash
cd install/docker
docker-compose up -d
```

## 🔐 安全与权限

本项目提供了完整的安全配置方案：

- **基于角色的访问控制 (RBAC)**: 管理员、开发者、测试员、访客
- **LDAP/AD 集成**: 企业级身份认证
- **API Token 管理**: 安全的接口访问
- **审计日志**: 操作追踪与合规

详见 [安全配置指南](docs/configuration/security.md)

## 📦 CI/CD 流水线

### 支持的技术栈

| 类型 | 技术栈 | 特性 |
|------|--------|------|
| 前端 | React | 构建、测试、部署、CDN刷新 |
| 后端 | NestJS | 构建、单元测试、E2E测试、Docker化 |
| 后端 | SpringBoot | Maven/Gradle构建、SonarQube、镜像推送 |
| 通用 | 多分支 | GitFlow、Trunk-based 支持 |

### 流水线示例

```groovy
@Library('knock-jenkins-shared') _

pipeline {
    agent any
    
    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }
        
        stage('Build') {
            steps {
                sh 'npm install && npm run build'
            }
        }
        
        stage('Test') {
            steps {
                sh 'npm run test:cov'
            }
        }
        
        stage('Deploy') {
            when { branch 'main' }
            steps {
                deployToProduction()
            }
        }
    }
}
```

## 🔗 第三方集成

- **GitLab**: Webhook、代码同步、MR触发
- **SonarQube**: 代码质量门禁
- **Nexus/Harbor**: 制品与镜像仓库
- **Kubernetes**: 云原生部署
- **钉钉/企业微信**: 消息通知

## 👥 团队角色

本方案针对 10 人左右团队设计：

| 角色 | 人数 | Jenkins 权限 |
|------|------|-------------|
| 技术负责人 | 1 | 管理员 |
| 后端开发 | 4 | 开发者（对应项目） |
| 前端开发 | 3 | 开发者（对应项目） |
| 测试工程师 | 1 | 测试员 |
| 运维工程师 | 1 | 管理员/运维 |

## 📚 文档导航

- [安装指南](docs/installation/README.md)
- [配置说明](docs/configuration/README.md)
- [最佳实践](docs/best-practices/README.md)
- [团队使用指南](docs/team-guide/README.md)
- [故障排查](docs/troubleshooting.md)

## 🤝 贡献指南

欢迎提交 Issue 和 Pull Request！

## 📄 License

MIT License - 详见 [LICENSE](LICENSE)

---

<p align="center">
  <strong>让 CI/CD 变得简单高效！</strong>
</p>

