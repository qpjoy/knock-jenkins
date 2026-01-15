# Jenkins 安装指南

## 安装方式选择

| 方式 | 适用场景 | 难度 | 推荐指数 |
|------|---------|------|---------|
| Docker Compose | 快速部署、测试环境 | ⭐ | ⭐⭐⭐⭐⭐ |
| Linux 原生 | 生产环境、追求性能 | ⭐⭐⭐ | ⭐⭐⭐⭐ |
| Windows | Windows 服务器 | ⭐⭐ | ⭐⭐⭐ |
| Kubernetes | 云原生环境 | ⭐⭐⭐⭐ | ⭐⭐⭐⭐ |

## 系统要求

### 硬件要求

| 规模 | CPU | 内存 | 磁盘 |
|------|-----|------|------|
| 小型 (5人以下) | 2核 | 4GB | 50GB |
| 中型 (10人) | 4核 | 8GB | 100GB |
| 大型 (50人以上) | 8核+ | 16GB+ | 500GB+ |

### 软件要求

- Java: JDK 11 或 JDK 17 (推荐)
- Docker: 20.10+ (如使用 Docker 方式)
- Git: 2.30+

## 安装方式

### 方式一：Docker Compose（推荐）

最简单快速的安装方式，适合大多数场景。

```bash
# 进入 Docker 安装目录
cd install/docker

# 复制环境变量配置
cp env.example.txt .env

# 编辑配置
vim .env

# 启动服务
docker-compose up -d

# 查看日志
docker-compose logs -f jenkins

# 获取初始密码
docker exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword
```

详细配置请参考 [Docker 安装指南](../../install/docker/README.md)

### 方式二：Linux 原生安装

#### Ubuntu/Debian

```bash
# 下载安装脚本
cd install/linux

# 执行安装
sudo bash install-jenkins-debian.sh

# 自定义安装
sudo bash install-jenkins-debian.sh --port 9090 --memory 2048m
```

#### CentOS/RHEL

```bash
# 执行安装
sudo bash install-jenkins-rhel.sh
```

详细配置请参考 [Linux 安装指南](../../install/linux/README.md)

### 方式三：Windows 安装

```powershell
# 以管理员身份运行 PowerShell
cd install\windows

# 执行安装
.\install-jenkins.ps1

# 自定义安装
.\install-jenkins.ps1 -InstallPath "D:\Jenkins" -HttpPort 9090
```

详细配置请参考 [Windows 安装指南](../../install/windows/README.md)

## 安装后配置

### 1. 完成安装向导

1. 访问 Jenkins: http://your-server:8080
2. 输入初始管理员密码
3. 选择 "Install suggested plugins"
4. 等待插件安装完成
5. 创建管理员账户
6. 配置 Jenkins URL

### 2. 基础系统配置

```
系统管理 > 系统配置
```

- **Jenkins URL**: 设置外部访问地址
- **系统管理员邮件地址**: admin@example.com
- **全局属性**: 添加环境变量

### 3. 安装额外插件

```
系统管理 > 插件管理 > 可选插件
```

推荐安装：
- Blue Ocean
- GitLab Plugin
- Role-based Authorization Strategy
- Pipeline
- Docker Pipeline
- Kubernetes

### 4. 配置工具

```
系统管理 > 全局工具配置
```

- **JDK**: 配置 JDK 11/17
- **Maven**: 配置 Maven 3.9
- **NodeJS**: 配置 Node.js 18/20
- **Git**: 配置 Git

### 5. 配置安全

```
系统管理 > 安全
```

- 配置安全域（本地用户/LDAP/AD）
- 配置授权策略
- 启用 CSRF 保护

## 验证安装

### 检查服务状态

```bash
# Linux
sudo systemctl status jenkins

# Docker
docker-compose ps

# Windows
Get-Service jenkins
```

### 检查版本

访问 Jenkins 页面底部或：

```bash
curl -s http://localhost:8080/api/json | jq .version
```

### 运行测试任务

1. 新建任务 > 流水线
2. 输入以下脚本：

```groovy
pipeline {
    agent any
    stages {
        stage('Test') {
            steps {
                echo 'Jenkins is working!'
                sh 'java -version'
                sh 'git --version'
            }
        }
    }
}
```

3. 保存并构建

## 升级 Jenkins

### Docker 方式

```bash
# 备份数据
docker run --rm -v jenkins-data:/data -v $(pwd):/backup alpine tar czf /backup/backup.tar.gz -C /data .

# 拉取新镜像
docker-compose pull

# 重启服务
docker-compose up -d
```

### Linux 方式

```bash
# 备份
sudo tar czf jenkins-backup.tar.gz /var/lib/jenkins

# 升级
sudo apt update && sudo apt upgrade jenkins  # Debian/Ubuntu
sudo yum update jenkins  # CentOS/RHEL

# 重启
sudo systemctl restart jenkins
```

## 常见问题

### 端口被占用

```bash
# 检查端口
netstat -tlnp | grep 8080

# 修改端口
# Docker: 修改 docker-compose.yml
# Linux: 修改 /etc/default/jenkins
```

### 内存不足

```bash
# 增加 JVM 内存
# 修改 JAVA_OPTS="-Xmx2g"
```

### 插件安装失败

1. 检查网络连接
2. 配置代理
3. 手动下载 .hpi 文件安装

## 下一步

- [配置说明](../configuration/)
- [团队使用指南](../team-guide/)
- [最佳实践](../best-practices/)

