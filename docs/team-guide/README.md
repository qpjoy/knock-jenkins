# 10 人团队 Jenkins 使用方案

## 概述

本方案为 10 人左右的开发团队设计，提供完整的 Jenkins CI/CD 解决方案，涵盖从安装部署到日常使用的各个方面。

## 团队结构

| 角色 | 人数 | 职责 | Jenkins 权限 |
|------|------|------|-------------|
| 技术负责人 | 1 | 技术决策、系统管理 | 管理员 |
| 后端开发 | 4 | 后端服务开发 | 开发者 |
| 前端开发 | 3 | 前端应用开发 | 开发者 |
| 测试工程师 | 1 | 质量保证 | 测试员 |
| 运维工程师 | 1 | 系统运维 | 运维员 |

## 基础设施

### 推荐配置

| 组件 | 配置 | 说明 |
|------|------|------|
| Jenkins Master | 4核 8GB 100GB | 主节点 |
| Jenkins Agent | 2核 4GB 50GB | 构建节点 x2 |
| GitLab | 4核 8GB 100GB | 代码仓库 |
| Docker Registry | 2核 4GB 500GB | 镜像仓库 |
| SonarQube | 2核 4GB 50GB | 代码质量 |

### 部署架构

```
┌─────────────────────────────────────────────────────────────┐
│                        开发人员                              │
└─────────────────────┬───────────────────────────────────────┘
                      │ 代码提交
                      ▼
┌─────────────────────────────────────────────────────────────┐
│                    GitLab (代码仓库)                         │
│  - 源码管理                                                  │
│  - Merge Request                                             │
│  - Webhook 触发构建                                          │
└─────────────────────┬───────────────────────────────────────┘
                      │ Webhook
                      ▼
┌─────────────────────────────────────────────────────────────┐
│               Jenkins Master (CI/CD 引擎)                    │
│  - 任务调度                                                  │
│  - 流水线管理                                                │
│  - 权限控制                                                  │
└───────┬─────────────────────────────────────┬───────────────┘
        │                                     │
        ▼                                     ▼
┌───────────────────┐           ┌────────────────────────────┐
│  Jenkins Agent 1  │           │      Jenkins Agent 2       │
│  (前端构建)        │           │      (后端构建)             │
│  - Node.js        │           │      - Java/Maven          │
│  - npm/pnpm       │           │      - Docker              │
└───────┬───────────┘           └────────────┬───────────────┘
        │                                     │
        ▼                                     ▼
┌───────────────────────────────────────────────────────────┐
│                   代码质量 & 安全扫描                       │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐       │
│  │  SonarQube  │  │    OWASP    │  │    Trivy    │       │
│  │  代码质量    │  │  依赖检查    │  │  镜像扫描   │       │
│  └─────────────┘  └─────────────┘  └─────────────┘       │
└───────────────────────────────────────────────────────────┘
                      │
                      ▼
┌───────────────────────────────────────────────────────────┐
│                    制品 & 部署                              │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐       │
│  │Docker Harbor│  │  Nexus      │  │ Kubernetes  │       │
│  │镜像仓库      │  │  制品仓库    │  │  容器编排   │       │
│  └─────────────┘  └─────────────┘  └─────────────┘       │
└───────────────────────────────────────────────────────────┘
                      │
                      ▼
┌───────────────────────────────────────────────────────────┐
│                    部署环境                                 │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐       │
│  │ Development │  │   Staging   │  │ Production  │       │
│  │   开发环境   │  │   预发环境   │  │   生产环境   │       │
│  └─────────────┘  └─────────────┘  └─────────────┘       │
└───────────────────────────────────────────────────────────┘
```

## 快速开始

### 1. 部署 Jenkins

推荐使用 Docker 方式部署：

```bash
cd install/docker
cp env.example.txt .env
# 编辑 .env 配置
docker-compose up -d
```

### 2. 初始化配置

1. 访问 Jenkins: http://your-server:8080
2. 使用初始密码登录
3. 安装推荐插件
4. 创建管理员账户
5. 配置系统设置

### 3. 配置 GitLab 集成

参考 [GitLab 集成指南](../../integrations/gitlab/README.md)

### 4. 创建项目任务

- 前端项目使用 [React 流水线模板](../../pipelines/frontend/react/)
- 后端 Node.js 使用 [NestJS 流水线模板](../../pipelines/backend/nestjs/)
- 后端 Java 使用 [SpringBoot 流水线模板](../../pipelines/backend/springboot/)

## 日常使用

### 开发人员

#### 触发构建

1. **自动触发**: 代码推送到 GitLab 自动触发
2. **手动触发**: 在 Jenkins 中点击 "Build Now"
3. **参数化构建**: 选择分支、环境等参数

#### 查看构建状态

1. 在 GitLab MR 页面查看状态标记
2. 在 Jenkins 查看构建日志
3. 通过钉钉/企业微信接收通知

#### 部署应用

1. 开发环境: 自动部署
2. 测试环境: MR 合并后自动部署
3. 生产环境: 手动触发，需审批

### 测试人员

#### 触发测试构建

1. 在 Jenkins 中找到测试任务
2. 点击 "Build with Parameters"
3. 选择测试环境和分支
4. 点击 "Build"

#### 查看测试报告

1. 构建完成后点击任务
2. 查看 "Test Results"
3. 查看 "Coverage Report"

### 运维人员

#### 监控 Jenkins

1. 检查系统状态: **系统管理** > **系统信息**
2. 查看队列: **Build Queue**
3. 监控节点: **系统管理** > **节点管理**

#### 常见运维操作

```bash
# 重启 Jenkins
docker-compose restart jenkins

# 查看日志
docker-compose logs -f jenkins

# 备份数据
docker run --rm \
    -v jenkins-data:/data \
    -v $(pwd)/backup:/backup \
    alpine tar czf /backup/jenkins-$(date +%Y%m%d).tar.gz -C /data .
```

## 工作流程

### Git 分支策略

```
main (生产分支)
  │
  ├── develop (开发主分支)
  │     │
  │     ├── feature/xxx (功能分支)
  │     │
  │     ├── bugfix/xxx (缺陷修复)
  │     │
  │     └── hotfix/xxx (紧急修复)
  │
  └── release/x.x (发布分支)
```

### CI/CD 流程

| 分支 | 触发 | 构建 | 测试 | 扫描 | 部署 |
|------|------|------|------|------|------|
| feature/* | Push | ✅ | ✅ | ❌ | ❌ |
| develop | Push/MR | ✅ | ✅ | ✅ | 开发环境 |
| release/* | MR | ✅ | ✅ | ✅ | 测试环境 |
| main | MR合并 | ✅ | ✅ | ✅ | 生产环境 |

### MR 流程

```
1. 开发人员创建 feature 分支
2. 完成开发，提交 MR 到 develop
3. Jenkins 自动构建和测试
4. 代码审查通过
5. 测试通过
6. 合并到 develop
7. 自动部署到开发环境
```

## 任务目录结构

建议按以下结构组织 Jenkins 任务：

```
Jenkins
├── frontend/                # 前端项目
│   ├── web-app             # Web 应用
│   ├── admin-portal        # 管理后台
│   └── mobile-h5           # H5 应用
├── backend/                 # 后端项目
│   ├── api-gateway         # API 网关
│   ├── user-service        # 用户服务
│   ├── order-service       # 订单服务
│   └── payment-service     # 支付服务
├── devops/                  # DevOps 任务
│   ├── deploy-scripts      # 部署脚本
│   ├── database-migration  # 数据库迁移
│   └── backup-jobs         # 备份任务
└── shared-library/          # 共享库
```

## 通知配置

### 钉钉通知

1. 创建钉钉机器人，获取 Webhook URL
2. 在 Jenkins 添加凭据
3. 在 Jenkinsfile 中使用:

```groovy
dingtalk(
    robot: 'dingding-robot',
    type: 'MARKDOWN',
    title: "构建通知",
    text: ["### 构建完成", "- 项目: ${JOB_NAME}"]
)
```

### 企业微信通知

```groovy
wxwork(
    robot: 'wxwork-robot',
    type: 'markdown',
    content: """
        ## 构建通知
        - 项目: ${JOB_NAME}
        - 状态: ${currentBuild.result}
    """
)
```

### 邮件通知

```groovy
emailext(
    subject: "Jenkins: ${JOB_NAME} #${BUILD_NUMBER}",
    body: '${JELLY_SCRIPT, template="html"}',
    recipientProviders: [developers(), requestor()]
)
```

## 常见问题

### Q: 构建队列积压怎么办？

A: 
1. 增加构建节点
2. 优化构建速度（缓存依赖）
3. 减少不必要的构建触发

### Q: 构建失败如何排查？

A:
1. 查看 Console Output
2. 检查代码变更
3. 本地复现问题
4. 查看 Jenkins 系统日志

### Q: 如何回滚部署？

A:
1. 使用上一个成功的构建重新部署
2. 或使用 K8s rollout undo

### Q: 忘记密码怎么办？

A:
1. 编辑 `config.xml`，禁用安全设置
2. 重启 Jenkins
3. 重新配置安全设置

## 最佳实践

1. **使用声明式流水线**: 更简洁、更易维护
2. **使用共享库**: 复用流水线代码
3. **参数化构建**: 灵活控制构建行为
4. **并行执行**: 加快构建速度
5. **缓存依赖**: 减少网络请求
6. **及时清理**: 定期清理旧构建
7. **监控告警**: 关注构建趋势
8. **文档更新**: 保持文档同步

## 相关文档

- [安装指南](../installation/)
- [配置说明](../configuration/)
- [最佳实践](../best-practices/)
- [故障排查](../troubleshooting.md)

