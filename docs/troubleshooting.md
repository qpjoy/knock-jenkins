# Jenkins 故障排查指南

## 常见问题

### 1. Jenkins 无法启动

#### 症状
- 服务启动失败
- 无法访问 Web 界面
- 端口无法连接

#### 排查步骤

```bash
# 1. 检查服务状态
sudo systemctl status jenkins

# 2. 查看详细日志
sudo journalctl -u jenkins -n 100

# 3. 检查端口占用
sudo netstat -tlnp | grep 8080

# 4. 检查 Java 版本
java -version

# 5. 检查磁盘空间
df -h

# 6. 检查内存使用
free -m
```

#### 常见原因及解决

| 原因 | 解决方案 |
|------|---------|
| Java 版本不兼容 | 安装 JDK 11 或 17 |
| 端口被占用 | 更改端口或停止占用进程 |
| 内存不足 | 增加内存或调整 JVM 参数 |
| 磁盘空间不足 | 清理磁盘或扩容 |
| 权限问题 | 检查 JENKINS_HOME 权限 |

### 2. 构建失败

#### 通用排查步骤

```bash
# 1. 查看构建日志
# 在 Jenkins UI 中点击 Console Output

# 2. 检查工作空间
ls -la /var/lib/jenkins/workspace/job-name

# 3. 手动执行命令测试
su - jenkins -s /bin/bash
cd /var/lib/jenkins/workspace/job-name
npm install  # 或其他构建命令
```

#### 常见构建失败原因

**依赖安装失败**
```bash
# 检查网络
curl -I https://registry.npmjs.org

# 使用镜像
npm config set registry https://registry.npmmirror.com

# Maven 镜像
# 配置 settings.xml 使用阿里云镜像
```

**权限问题**
```bash
# 检查文件权限
ls -la

# 修复权限
sudo chown -R jenkins:jenkins /var/lib/jenkins/workspace
```

**环境变量缺失**
```groovy
// 在 Jenkinsfile 中添加
environment {
    PATH = "/usr/local/bin:${PATH}"
    NODE_HOME = "/usr/local/node"
}
```

### 3. 插件问题

#### 插件安装失败

```bash
# 1. 检查网络连接
curl -I https://updates.jenkins.io

# 2. 更新插件中心
# 系统管理 > 插件管理 > 高级 > 检查更新

# 3. 手动下载安装
# 下载 .hpi 文件
# 系统管理 > 插件管理 > 高级 > 上传插件
```

#### 插件兼容性问题

```bash
# 1. 检查 Jenkins 版本
cat /var/lib/jenkins/config.xml | grep version

# 2. 检查插件依赖
# 系统管理 > 关于 Jenkins

# 3. 回滚插件版本
# 删除 $JENKINS_HOME/plugins/plugin-name.jpi
# 安装旧版本
```

### 4. 凭据问题

#### 凭据不可用

```groovy
// 检查凭据 ID 是否正确
withCredentials([string(credentialsId: 'my-secret', variable: 'SECRET')]) {
    echo "Credential loaded: ${SECRET != null}"
}
```

#### 排查步骤

1. 确认凭据 ID 正确
2. 检查凭据作用域（全局/文件夹）
3. 检查用户权限（是否有查看凭据权限）
4. 验证凭据内容是否正确

### 5. Git 相关问题

#### 克隆失败

```bash
# 1. 测试 Git 连接
su - jenkins -s /bin/bash
git ls-remote https://gitlab.example.com/project.git

# 2. SSH 密钥问题
ssh -T git@gitlab.example.com

# 3. 凭据问题
# 检查 Jenkins 中的 Git 凭据配置
```

#### 常见 Git 错误

| 错误 | 解决方案 |
|------|---------|
| Permission denied (publickey) | 添加 SSH 密钥到 GitLab |
| SSL certificate problem | 配置证书或禁用验证（不推荐） |
| Repository not found | 检查 URL 和权限 |
| Authentication failed | 更新凭据 |

### 6. Docker 相关问题

#### Docker 命令无法执行

```bash
# 1. 检查 Docker 守护进程
sudo systemctl status docker

# 2. 检查 jenkins 用户权限
sudo usermod -aG docker jenkins
sudo systemctl restart jenkins

# 3. 检查 Docker socket 权限
ls -la /var/run/docker.sock
```

#### 镜像构建失败

```bash
# 1. 检查 Dockerfile
docker build -t test . --no-cache

# 2. 检查磁盘空间
docker system df
docker system prune -a

# 3. 检查网络
docker run --rm alpine ping -c 3 google.com
```

### 7. Kubernetes 部署问题

#### kubectl 命令失败

```bash
# 1. 检查 kubeconfig
cat $KUBECONFIG
kubectl config current-context

# 2. 测试连接
kubectl get nodes

# 3. 检查权限
kubectl auth can-i create deployments
```

#### 部署失败

```bash
# 1. 查看 Pod 状态
kubectl get pods -n namespace
kubectl describe pod pod-name -n namespace

# 2. 查看日志
kubectl logs pod-name -n namespace

# 3. 检查事件
kubectl get events -n namespace --sort-by=.lastTimestamp
```

### 8. 性能问题

#### Jenkins 响应慢

```bash
# 1. 检查系统资源
top
htop

# 2. 检查 JVM
jstat -gc $(pgrep -f jenkins)

# 3. 增加内存
# 修改 JAVA_OPTS="-Xmx2g"
```

#### 构建队列积压

1. 增加构建代理
2. 优化流水线（并行执行）
3. 配置构建并发限制
4. 清理不活跃的任务

### 9. 网络问题

#### 无法访问外部服务

```bash
# 1. 测试网络连通性
curl -I https://api.example.com

# 2. 检查 DNS
nslookup api.example.com

# 3. 检查防火墙
sudo iptables -L
sudo firewall-cmd --list-all
```

#### 代理配置

```bash
# 系统管理 > 插件管理 > 高级 > HTTP 代理配置

# 或在启动参数中配置
JAVA_OPTS="-Dhttp.proxyHost=proxy.example.com -Dhttp.proxyPort=8080"
```

## 日志分析

### 查看 Jenkins 日志

```bash
# Linux
sudo journalctl -u jenkins -f

# Docker
docker logs -f jenkins

# 日志文件
tail -f /var/log/jenkins/jenkins.log
```

### 启用调试日志

```
系统管理 > 系统日志 > 添加新日志记录器
```

常用日志记录器：
- `hudson.plugins.git` - Git 插件
- `org.jenkinsci.plugins.gitclient` - Git 客户端
- `com.cloudbees.plugins.credentials` - 凭据
- `hudson.security` - 安全相关

## 恢复操作

### 重置管理员密码

```bash
# 1. 停止 Jenkins
sudo systemctl stop jenkins

# 2. 编辑 config.xml
sudo vim /var/lib/jenkins/config.xml

# 3. 禁用安全
# 将 <useSecurity>true</useSecurity> 改为 false

# 4. 重启 Jenkins
sudo systemctl start jenkins

# 5. 重新配置安全
```

### 恢复备份

```bash
# 1. 停止 Jenkins
sudo systemctl stop jenkins

# 2. 备份当前数据
sudo mv /var/lib/jenkins /var/lib/jenkins.bak

# 3. 恢复备份
sudo tar xzf jenkins-backup.tar.gz -C /

# 4. 设置权限
sudo chown -R jenkins:jenkins /var/lib/jenkins

# 5. 重启 Jenkins
sudo systemctl start jenkins
```

### 重建索引

```
系统管理 > 脚本命令行

// 重建任务索引
Jenkins.instance.reload()
```

## 获取帮助

### 收集诊断信息

```
系统管理 > 故障排除 > 生成诊断报告
```

### 有用资源

- [Jenkins 官方文档](https://www.jenkins.io/doc/)
- [Jenkins 社区论坛](https://community.jenkins.io/)
- [Stack Overflow](https://stackoverflow.com/questions/tagged/jenkins)
- [Jenkins Jira](https://issues.jenkins.io/)

### 报告问题清单

1. Jenkins 版本
2. 相关插件及版本
3. 操作系统信息
4. Java 版本
5. 完整错误日志
6. 重现步骤
7. 期望行为

