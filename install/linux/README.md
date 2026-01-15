# Linux Jenkins 安装指南

## 系统要求

| 发行版 | 最低版本 | 推荐版本 |
|--------|---------|---------|
| Ubuntu | 20.04 LTS | 22.04 LTS |
| Debian | 10 (Buster) | 11 (Bullseye) |
| CentOS | 7 | 8 Stream |
| RHEL | 7 | 8+ |
| Rocky/Alma | 8 | 9 |

### 硬件要求

- CPU: 2 核+
- 内存: 4GB+ (推荐 8GB)
- 磁盘: 20GB+ SSD

## 快速安装

### Debian/Ubuntu

```bash
# 下载并执行安装脚本
sudo bash install-jenkins-debian.sh
```

### CentOS/RHEL

```bash
# 下载并执行安装脚本
sudo bash install-jenkins-rhel.sh
```

## 自定义安装

```bash
# 自定义端口和内存
sudo bash install-jenkins-debian.sh --port 9090 --memory 2048m

# 跳过 Java 安装（如已安装）
sudo bash install-jenkins-debian.sh --skip-java
```

### 参数说明

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `--port` | 8080 | HTTP 端口 |
| `--memory` | 1024m | JVM 堆内存 |
| `--skip-java` | - | 跳过 Java 安装 |
| `--help` | - | 显示帮助 |

## 安装后配置

### 1. 获取初始密码

```bash
sudo cat /var/lib/jenkins/secrets/initialAdminPassword
```

### 2. 完成安装向导

1. 访问 `http://your-server:8080`
2. 输入初始管理员密码
3. 选择 "Install suggested plugins"
4. 创建管理员账户
5. 配置 Jenkins URL

## 服务管理

```bash
# 查看状态
sudo systemctl status jenkins

# 启动服务
sudo systemctl start jenkins

# 停止服务
sudo systemctl stop jenkins

# 重启服务
sudo systemctl restart jenkins

# 开机自启
sudo systemctl enable jenkins

# 禁止开机自启
sudo systemctl disable jenkins
```

## 日志查看

```bash
# 实时查看日志
sudo journalctl -u jenkins -f

# 查看最近 100 行
sudo journalctl -u jenkins -n 100

# 查看今天的日志
sudo journalctl -u jenkins --since today
```

## 配置文件位置

| 文件/目录 | 用途 |
|----------|------|
| `/var/lib/jenkins/` | JENKINS_HOME |
| `/var/lib/jenkins/config.xml` | 主配置文件 |
| `/var/lib/jenkins/jobs/` | 任务配置 |
| `/var/lib/jenkins/plugins/` | 插件目录 |
| `/etc/default/jenkins` | 启动配置 (Debian) |
| `/etc/sysconfig/jenkins` | 启动配置 (RHEL) |

## 修改 JVM 配置

### Debian/Ubuntu

```bash
sudo vi /etc/default/jenkins
# 修改 JAVA_OPTS
```

### CentOS/RHEL

```bash
sudo vi /etc/sysconfig/jenkins
# 修改 JENKINS_JAVA_OPTIONS
```

或使用 systemd override:

```bash
sudo systemctl edit jenkins
# 添加:
# [Service]
# Environment="JAVA_OPTS=-Xmx2048m -Djava.awt.headless=true"

sudo systemctl daemon-reload
sudo systemctl restart jenkins
```

## 故障排查

### Jenkins 无法启动

1. 检查 Java 版本:
   ```bash
   java -version
   # 需要 Java 11 或 17
   ```

2. 检查端口占用:
   ```bash
   sudo ss -tlnp | grep 8080
   ```

3. 检查权限:
   ```bash
   ls -la /var/lib/jenkins/
   # 应该属于 jenkins:jenkins
   ```

4. 查看详细日志:
   ```bash
   sudo journalctl -u jenkins -xe
   ```

### 防火墙问题

#### UFW (Ubuntu)

```bash
sudo ufw allow 8080/tcp
sudo ufw reload
```

#### firewalld (CentOS/RHEL)

```bash
sudo firewall-cmd --permanent --add-port=8080/tcp
sudo firewall-cmd --reload
```

### SELinux 问题 (CentOS/RHEL)

```bash
# 临时禁用测试
sudo setenforce 0

# 允许 Jenkins 端口
sudo semanage port -a -t http_port_t -p tcp 8080
```

## 安全加固

### 1. 修改默认端口

```bash
sudo bash install-jenkins-debian.sh --port 9090
```

### 2. 配置 HTTPS (使用 Nginx 反向代理)

```bash
sudo apt install nginx -y

# 配置 Nginx
sudo vi /etc/nginx/sites-available/jenkins
```

```nginx
upstream jenkins {
    keepalive 32;
    server 127.0.0.1:8080;
}

server {
    listen 80;
    server_name jenkins.example.com;
    return 301 https://$host$request_uri;
}

server {
    listen 443 ssl http2;
    server_name jenkins.example.com;

    ssl_certificate /etc/ssl/certs/jenkins.crt;
    ssl_certificate_key /etc/ssl/private/jenkins.key;

    location / {
        proxy_pass http://jenkins;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

### 3. 限制访问 IP

```bash
# UFW
sudo ufw allow from 10.0.0.0/8 to any port 8080

# firewalld
sudo firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="10.0.0.0/8" port protocol="tcp" port="8080" accept'
```

## 卸载

```bash
# Debian/Ubuntu
sudo apt purge jenkins -y
sudo rm -rf /var/lib/jenkins

# CentOS/RHEL
sudo yum remove jenkins -y
sudo rm -rf /var/lib/jenkins
```

