# Windows Jenkins 安装指南

## 系统要求

- Windows Server 2016+ 或 Windows 10/11
- 至少 4GB RAM（推荐 8GB+）
- 至少 10GB 可用磁盘空间
- PowerShell 5.1+

## 快速安装

### 使用默认配置

```powershell
# 以管理员身份运行 PowerShell
.\install-jenkins.ps1
```

### 自定义安装

```powershell
# 自定义版本、路径和端口
.\install-jenkins.ps1 -JenkinsVersion "2.426.3" -InstallPath "D:\Jenkins" -HttpPort 9090
```

### 参数说明

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `-JenkinsVersion` | 2.426.3 | Jenkins LTS 版本 |
| `-JdkVersion` | 17 | OpenJDK 版本 |
| `-InstallPath` | C:\Jenkins | 安装目录 |
| `-HttpPort` | 8080 | HTTP 端口 |
| `-SkipJdk` | false | 跳过 JDK 安装 |
| `-Silent` | false | 静默安装模式 |

## 安装后配置

### 1. 获取初始密码

安装脚本会自动显示初始管理员密码，也可以从以下位置获取：

```powershell
Get-Content "C:\Jenkins\jenkins_home\secrets\initialAdminPassword"
```

### 2. 完成安装向导

1. 访问 `http://localhost:8080`
2. 输入初始密码
3. 选择 "Install suggested plugins"
4. 创建管理员账户
5. 配置 Jenkins URL

### 3. 配置为 Windows 服务

推荐使用 NSSM 将 Jenkins 配置为服务：

```powershell
# 安装 NSSM
choco install nssm -y

# 创建服务
nssm install Jenkins "C:\Program Files\OpenJDK\jdk-17\bin\java.exe"
nssm set Jenkins AppParameters "-Xmx1024m -jar C:\Jenkins\jenkins.war --httpPort=8080"
nssm set Jenkins AppDirectory C:\Jenkins
nssm set Jenkins AppEnvironmentExtra "JENKINS_HOME=C:\Jenkins\jenkins_home"
nssm set Jenkins Start SERVICE_AUTO_START

# 启动服务
nssm start Jenkins
```

## 卸载

```powershell
# 完整卸载
.\uninstall-jenkins.ps1

# 保留数据卸载
.\uninstall-jenkins.ps1 -KeepData
```

## 故障排查

### Jenkins 无法启动

1. 检查 Java 是否正确安装：
   ```powershell
   java -version
   ```

2. 检查端口是否被占用：
   ```powershell
   netstat -ano | findstr :8080
   ```

3. 查看日志文件：
   ```powershell
   Get-Content "C:\Jenkins\jenkins_home\jenkins.log" -Tail 100
   ```

### 防火墙问题

```powershell
# 检查防火墙规则
Get-NetFirewallRule -DisplayName "*Jenkins*"

# 手动添加规则
New-NetFirewallRule -DisplayName "Jenkins" -Direction Inbound -Protocol TCP -LocalPort 8080 -Action Allow
```

## 推荐插件

安装完成后，建议安装以下插件：

- Blue Ocean（现代化 UI）
- GitLab Plugin（GitLab 集成）
- Pipeline（流水线支持）
- Credentials Binding（凭据管理）
- Role-based Authorization Strategy（角色权限）

