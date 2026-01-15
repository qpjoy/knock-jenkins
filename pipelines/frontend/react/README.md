# React 项目 CI/CD 流水线

## 概述

本流水线为 React 项目提供完整的 CI/CD 能力，支持 Create React App、Vite、Next.js 等框架。

## 流水线阶段

```
Checkout → Install → Lint/TypeCheck → Test → SonarQube → Build → CDN → Docker → Deploy → Notify
```

### 各阶段说明

| 阶段 | 说明 | 触发条件 |
|------|------|---------|
| Checkout | 检出代码 | 始终 |
| Install Dependencies | 安装依赖 | 始终 |
| Code Quality | ESLint + TypeScript 检查 | 始终 |
| Test | Jest 单元测试 | 未跳过 |
| SonarQube Analysis | 代码质量扫描 | main 分支 |
| Build | 构建静态资源 | 始终 |
| Upload to CDN | 上传到 OSS/CDN | 手动开启 |
| Purge CDN Cache | 刷新 CDN 缓存 | 生产环境 |
| Build Docker Image | 构建 Nginx 镜像 | main/develop 分支 |
| Deploy | 部署到服务器 | 手动触发 |

## 支持的框架

| 框架 | 构建命令 | 输出目录 |
|------|---------|---------|
| Create React App | `npm run build` | `build/` |
| Vite | `npm run build` | `dist/` |
| Next.js (静态) | `npm run build && npm run export` | `out/` |

## 使用方法

### 1. 项目要求

确保项目 `package.json` 包含以下脚本：

```json
{
  "scripts": {
    "build": "react-scripts build",
    "test": "react-scripts test",
    "lint": "eslint src --ext .ts,.tsx",
    "type-check": "tsc --noEmit"
  }
}
```

### 2. 添加 Jenkinsfile

在项目根目录创建 `Jenkinsfile`：

```groovy
@Library('knock-jenkins-shared') _

reactPipeline {
    appName = 'my-react-app'
    dockerRegistry = 'registry.example.com'
    cdnBucket = 'my-cdn-bucket'
}
```

### 3. 添加 Dockerfile 和 nginx.conf

复制本目录的 `Dockerfile` 和 `nginx.conf` 到项目根目录。

### 4. 配置凭据

| 凭据 ID | 类型 | 说明 |
|---------|------|------|
| docker-hub | Username/Password | Docker 仓库凭据 |
| oss-access-key | Secret text | OSS Access Key |
| oss-secret-key | Secret text | OSS Secret Key |
| cdn-url | Secret text | CDN 域名 |

## 环境变量配置

### Create React App

```bash
# .env.development
REACT_APP_API_URL=https://api-dev.example.com
REACT_APP_CDN_URL=https://cdn-dev.example.com

# .env.production
REACT_APP_API_URL=https://api.example.com
REACT_APP_CDN_URL=https://cdn.example.com
```

### Vite

```bash
# .env.development
VITE_API_URL=https://api-dev.example.com
VITE_CDN_URL=https://cdn-dev.example.com

# .env.production
VITE_API_URL=https://api.example.com
VITE_CDN_URL=https://cdn.example.com
```

## Docker 部署

### 构建镜像

```bash
docker build -t my-react-app:latest \
    --build-arg REACT_APP_API_URL=https://api.example.com \
    -f Dockerfile .
```

### 运行容器

```bash
docker run -d \
    --name my-react-app \
    -p 80:80 \
    my-react-app:latest
```

## CDN 部署

### 阿里云 OSS

```bash
# 安装 ossutil
pip install ossutil64

# 上传静态资源
ossutil64 cp -r build/ oss://my-bucket/react-app/ \
    --access-key-id=xxx \
    --access-key-secret=xxx \
    --endpoint=oss-cn-shanghai.aliyuncs.com
```

### 腾讯云 COS

```bash
# 安装 coscmd
pip install coscmd

# 配置
coscmd config -a xxx -s xxx -b my-bucket -r ap-shanghai

# 上传
coscmd upload -r build/ /react-app/
```

## Nginx 配置说明

### Gzip 压缩

已启用 Gzip 压缩，支持以下文件类型：
- text/plain, text/css, text/xml
- application/json, application/javascript
- image/svg+xml

### 缓存策略

| 文件类型 | 缓存时间 | 说明 |
|---------|---------|------|
| `.js`, `.css` | 1 年 | 文件名包含 hash，强缓存 |
| 图片/字体 | 1 个月 | 公共缓存 |
| `.html` | 不缓存 | 每次请求服务器 |
| Service Worker | 不缓存 | 确保更新 |

### SPA 路由

配置了 `try_files $uri $uri/ /index.html`，支持 HTML5 History API。

### API 代理

如需代理 API 请求，取消注释 `location /api/` 配置块。

## 测试配置

### Jest 配置

```javascript
// jest.config.js
module.exports = {
  testEnvironment: 'jsdom',
  setupFilesAfterEnv: ['<rootDir>/src/setupTests.ts'],
  collectCoverageFrom: [
    'src/**/*.{ts,tsx}',
    '!src/**/*.d.ts',
    '!src/index.tsx'
  ],
  coverageReporters: ['lcov', 'text', 'html'],
  reporters: [
    'default',
    ['jest-junit', { outputDirectory: '.', outputName: 'junit.xml' }]
  ]
};
```

### 安装测试依赖

```bash
npm install --save-dev jest-junit @testing-library/react @testing-library/jest-dom
```

## 故障排查

### 构建失败

1. 检查 Node.js 版本 (推荐 18+)
2. 删除 node_modules 重新安装
3. 检查 TypeScript 类型错误

### 镜像过大

1. 使用多阶段构建
2. 清理不必要的依赖
3. 使用 Alpine 基础镜像

### Nginx 配置错误

```bash
# 测试配置
docker run --rm -v $(pwd)/nginx.conf:/etc/nginx/nginx.conf:ro nginx nginx -t

# 查看日志
docker logs my-react-app
```

### CDN 缓存问题

1. 确保 HTML 文件不被缓存
2. JS/CSS 文件名包含 hash
3. 部署后刷新 CDN 缓存

