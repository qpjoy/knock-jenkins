# NestJS 项目 CI/CD 流水线

## 概述

本流水线为 NestJS 项目提供完整的 CI/CD 能力，包括测试、构建、扫描、部署等阶段。

## 流水线阶段

```
Checkout → Install → Lint/Format → Test → SonarQube → Build → Docker → Deploy → Notify
```

### 各阶段说明

| 阶段 | 说明 | 触发条件 |
|------|------|---------|
| Checkout | 检出代码 | 始终 |
| Install Dependencies | 安装依赖 | 始终 |
| Code Quality | ESLint + Format 检查 | 始终 |
| Test | 单元测试 + E2E 测试 | 未跳过 |
| SonarQube Analysis | 代码质量扫描 | main 分支 |
| Quality Gate | 质量门禁 | main 分支 |
| Build Application | 编译 TypeScript | 始终 |
| Build Docker Image | 构建镜像 | main/develop 分支 |
| Deploy | 部署到环境 | 手动触发 |
| Notify | 通知 | 构建完成 |

## 使用方法

### 1. 项目要求

确保项目 `package.json` 包含以下脚本：

```json
{
  "scripts": {
    "build": "nest build",
    "lint": "eslint \"{src,apps,libs,test}/**/*.ts\"",
    "format:check": "prettier --check \"src/**/*.ts\"",
    "test": "jest",
    "test:cov": "jest --coverage",
    "test:e2e": "jest --config ./test/jest-e2e.json"
  }
}
```

### 2. 添加 Jenkinsfile

在项目根目录创建 `Jenkinsfile`：

```groovy
@Library('knock-jenkins-shared') _

nestjsPipeline {
    appName = 'my-nestjs-app'
    dockerRegistry = 'registry.example.com'
}
```

或直接复制本目录的 `Jenkinsfile`。

### 3. 配置凭据

在 Jenkins 中配置以下凭据：

| 凭据 ID | 类型 | 说明 |
|---------|------|------|
| docker-hub | Username/Password | Docker 仓库凭据 |
| docker-registry-url | Secret text | Docker 仓库地址 |
| sonarqube-token | Secret text | SonarQube Token |
| deploy-ssh-key | SSH Private Key | 部署 SSH 密钥 |
| dingding-robot | Secret text | 钉钉机器人 Token |

### 4. 创建 Jenkins 任务

1. 新建任务 > 流水线
2. 配置 Git 仓库
3. 构建触发器：GitLab webhook 或定时构建
4. 保存并运行

## 部署配置

### 开发环境

```bash
# 触发构建并部署到开发环境
curl -X POST "http://jenkins/job/my-app/buildWithParameters?DEPLOY_ENV=development"
```

### 生产环境

生产环境部署需要手动确认：

1. 在 Jenkins 中打开构建
2. 参数选择 `production`
3. 确认部署

## Docker 镜像

### 构建镜像

```bash
docker build -t my-nestjs-app:latest -f Dockerfile .
```

### 运行容器

```bash
docker run -d \
    --name my-nestjs-app \
    -p 3000:3000 \
    -e NODE_ENV=production \
    -e DATABASE_URL=postgres://... \
    my-nestjs-app:latest
```

## 环境变量

| 变量 | 说明 | 默认值 |
|------|------|--------|
| NODE_ENV | 运行环境 | production |
| PORT | 监听端口 | 3000 |
| DATABASE_URL | 数据库连接 | - |
| REDIS_URL | Redis 连接 | - |

## SonarQube 配置

在项目根目录创建 `sonar-project.properties`：

```properties
sonar.projectKey=my-nestjs-app
sonar.projectName=My NestJS App
sonar.projectVersion=1.0

sonar.sources=src
sonar.tests=test
sonar.exclusions=**/*.spec.ts,**/*.e2e-spec.ts

sonar.typescript.lcov.reportPaths=coverage/lcov.info
sonar.testExecutionReportPaths=test-report.xml

sonar.javascript.lcov.reportPaths=coverage/lcov.info
```

## 测试报告

### Jest 配置

在 `package.json` 或 `jest.config.js` 中添加：

```javascript
module.exports = {
  // ... 其他配置
  reporters: [
    'default',
    ['jest-junit', {
      outputDirectory: '.',
      outputName: 'junit.xml'
    }]
  ],
  coverageReporters: ['lcov', 'text', 'html']
};
```

安装依赖：

```bash
npm install --save-dev jest-junit
```

## 故障排查

### 构建失败

1. 检查 Node.js 版本
2. 清理 node_modules 重新安装
3. 查看 Jenkins 控制台日志

### 测试失败

1. 本地运行测试验证
2. 检查测试数据库配置
3. 查看测试覆盖率报告

### Docker 构建失败

1. 检查 Dockerfile 语法
2. 确认 Docker 守护进程运行
3. 检查磁盘空间

### 部署失败

1. 检查 SSH 连接
2. 验证目标服务器 Docker 状态
3. 检查端口占用

