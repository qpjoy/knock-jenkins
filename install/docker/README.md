# Docker Jenkins 部署指南

## 概述

本方案使用 Docker Compose 部署 Jenkins CI/CD 环境，适用于中小团队。

### 包含服务

| 服务 | 说明 | 端口 |
|------|------|------|
| Jenkins Master | 主节点 | 8080, 50000 |
| Docker-in-Docker | 容器构建 | 2376 |
| Jenkins Agent | 构建节点（可选） | - |
| Nginx | 反向代理（可选） | 80, 443 |

## 快速开始

### 1. 准备环境

```bash
# 确保已安装 Docker 和 Docker Compose
docker --version
docker compose version

# 克隆项目
cd install/docker
```

### 2. 配置环境变量

```bash
# 复制环境变量模板
cp .env.example .env

# 编辑配置
vi .env
```

### 3. 启动服务

```bash
# 基本启动（Jenkins + Docker-in-Docker）
docker compose up -d

# 查看日志
docker compose logs -f jenkins

# 等待启动完成后获取初始密码（如未使用 JCasC）
docker exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword
```

### 4. 访问 Jenkins

- 地址: http://localhost:8080
- 默认用户: admin
- 默认密码: admin123 (来自 .env 配置)

## 进阶配置

### 启动构建 Agent

```bash
# 1. 在 Jenkins 中创建 Agent 节点，获取 Secret
# 2. 更新 .env 中的 JENKINS_AGENT_SECRET
# 3. 启动 Agent

docker compose --profile agent up -d
```

### 启用 HTTPS (Nginx)

```bash
# 1. 准备 SSL 证书
mkdir -p nginx/ssl
cp your-cert.crt nginx/ssl/
cp your-cert.key nginx/ssl/

# 2. 创建 Nginx 配置
cat > nginx/nginx.conf << 'EOF'
events {
    worker_connections 1024;
}

http {
    upstream jenkins {
        server jenkins:8080;
        keepalive 32;
    }

    server {
        listen 80;
        server_name jenkins.example.com;
        return 301 https://$host$request_uri;
    }

    server {
        listen 443 ssl http2;
        server_name jenkins.example.com;

        ssl_certificate /etc/nginx/ssl/your-cert.crt;
        ssl_certificate_key /etc/nginx/ssl/your-cert.key;

        location / {
            proxy_pass http://jenkins;
            proxy_http_version 1.1;
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto $scheme;
            proxy_set_header Upgrade $http_upgrade;
            proxy_set_header Connection "upgrade";
            proxy_read_timeout 90;
        }
    }
}
EOF

# 3. 启动 Nginx
docker compose --profile nginx up -d
```

## 文件结构

```
docker/
├── docker-compose.yml    # 主编排文件
├── Dockerfile           # 自定义 Jenkins 镜像
├── plugins.txt          # 预装插件列表
├── .env.example         # 环境变量模板
├── casc/               # 配置即代码
│   └── jenkins.yaml    # JCasC 主配置
└── nginx/              # Nginx 配置（可选）
    ├── nginx.conf
    └── ssl/
```

## 配置即代码 (JCasC)

本方案使用 Jenkins Configuration as Code (JCasC) 实现配置即代码，支持：

- 用户和权限管理
- 凭据配置
- 工具配置
- 插件配置
- 初始任务创建

修改 `casc/jenkins.yaml` 后重启 Jenkins 即可应用：

```bash
docker compose restart jenkins
```

## 数据持久化

| 卷名 | 用途 |
|------|------|
| jenkins-data | Jenkins 主数据 |
| jenkins-docker-certs | Docker TLS 证书 |
| jenkins-agent-workdir | Agent 工作目录 |

### 备份数据

```bash
# 备份 Jenkins 数据
docker run --rm \
    -v jenkins-data:/data \
    -v $(pwd)/backup:/backup \
    alpine tar czf /backup/jenkins-backup-$(date +%Y%m%d).tar.gz -C /data .
```

### 恢复数据

```bash
# 停止 Jenkins
docker compose down

# 恢复数据
docker run --rm \
    -v jenkins-data:/data \
    -v $(pwd)/backup:/backup \
    alpine tar xzf /backup/jenkins-backup-20260114.tar.gz -C /data

# 重新启动
docker compose up -d
```

## 常用命令

```bash
# 查看运行状态
docker compose ps

# 查看日志
docker compose logs -f jenkins

# 进入 Jenkins 容器
docker exec -it jenkins bash

# 重启 Jenkins
docker compose restart jenkins

# 停止所有服务
docker compose down

# 完全清理（包括数据）
docker compose down -v

# 重新构建镜像
docker compose build --no-cache
```

## 故障排查

### Jenkins 无法启动

```bash
# 查看详细日志
docker compose logs jenkins

# 检查容器状态
docker inspect jenkins

# 检查权限
docker exec jenkins ls -la /var/jenkins_home
```

### Docker 构建失败

```bash
# 检查 Docker-in-Docker 状态
docker compose logs docker

# 测试 Docker 连接
docker exec jenkins docker info
```

### 插件安装失败

```bash
# 手动安装插件
docker exec jenkins jenkins-plugin-cli --plugins git:latest

# 或进入容器安装
docker exec -it jenkins bash
jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt
```

## 资源需求

| 组件 | CPU | 内存 | 磁盘 |
|------|-----|------|------|
| Jenkins | 2核 | 2GB | 20GB |
| Docker-in-Docker | 1核 | 1GB | 20GB |
| Agent | 1核 | 1GB | 10GB |
| **合计** | 4核 | 4GB | 50GB |

## 安全建议

1. **修改默认密码**: 首次启动后立即修改 admin 密码
2. **使用 HTTPS**: 生产环境启用 Nginx + SSL
3. **网络隔离**: 使用 Docker 网络隔离服务
4. **定期备份**: 设置自动备份任务
5. **限制访问**: 配置防火墙或安全组

