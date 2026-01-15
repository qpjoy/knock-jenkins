# Jenkins 安全与权限配置

## 概述

本目录包含 Jenkins 安全配置的最佳实践，适用于 10 人左右团队。

## 配置文件

| 文件 | 说明 |
|------|------|
| `rbac-config.yaml` | 基于角色的访问控制配置 |
| `ldap-config.yaml` | LDAP/AD 集成配置 |
| `api-tokens.md` | API Token 使用指南 |

## 团队角色设计

### 建议的角色分配 (10人团队)

| 角色 | 人数 | Jenkins 权限 | 职责 |
|------|------|-------------|------|
| 技术负责人 | 1 | admin | 系统管理，全局配置 |
| 运维工程师 | 1 | ops | 部署管理，节点维护 |
| 后端开发 | 4 | developer | 后端项目构建 |
| 前端开发 | 3 | developer | 前端项目构建 |
| 测试工程师 | 1 | tester | 触发测试，查看报告 |

## 权限矩阵

### 全局权限

| 权限 | admin | ops | developer | tester | viewer |
|------|:-----:|:---:|:---------:|:------:|:------:|
| 系统管理 | ✅ | ❌ | ❌ | ❌ | ❌ |
| 查看 Jenkins | ✅ | ✅ | ✅ | ✅ | ✅ |
| 管理节点 | ✅ | ✅ | ❌ | ❌ | ❌ |
| 管理凭据 | ✅ | ✅ | ❌ | ❌ | ❌ |

### 任务权限

| 权限 | admin | ops | developer | tester | viewer |
|------|:-----:|:---:|:---------:|:------:|:------:|
| 创建任务 | ✅ | ✅ | ❌ | ❌ | ❌ |
| 配置任务 | ✅ | ✅ | ❌ | ❌ | ❌ |
| 删除任务 | ✅ | ✅ | ❌ | ❌ | ❌ |
| 触发构建 | ✅ | ✅ | ✅ | ✅ | ❌ |
| 取消构建 | ✅ | ✅ | ✅ | ✅ | ❌ |
| 查看任务 | ✅ | ✅ | ✅ | ✅ | ✅ |
| 查看工作空间 | ✅ | ✅ | ✅ | ❌ | ❌ |

## 配置步骤

### 1. 安装权限插件

首先安装 Role-based Authorization Strategy 插件：

```
系统管理 > 插件管理 > 可选插件 > 搜索 "Role-based" > 安装
```

### 2. 启用 Role-Based Strategy

```
系统管理 > 安全 > 授权策略 > Role-Based Strategy
```

### 3. 配置全局角色

```
系统管理 > Manage and Assign Roles > Manage Roles
```

添加以下角色：

**admin 角色**
- Pattern: `.*`
- 权限: 全选

**ops 角色**
- Pattern: `.*`
- 权限: Overall/Read, Agent/*, Job/Build|Cancel|Configure|Create|Delete|Read|Workspace, Run/*, View/*

**developer 角色**
- Pattern: `.*`
- 权限: Overall/Read, Job/Build|Cancel|Read|Workspace, Run/Replay|Update, View/Read

**tester 角色**
- Pattern: `.*`
- 权限: Overall/Read, Job/Build|Cancel|Read, Run/Update, View/Read

**viewer 角色**
- Pattern: `.*`
- 权限: Overall/Read, Job/Read, View/Read

### 4. 配置项目角色 (可选)

为不同项目文件夹配置独立权限：

**frontend-dev 角色**
- Pattern: `frontend/.*`
- 权限: Job/Build|Cancel|Read|Workspace, Run/*

**backend-dev 角色**
- Pattern: `backend/.*`
- 权限: Job/Build|Cancel|Read|Workspace, Run/*

### 5. 分配用户角色

```
系统管理 > Manage and Assign Roles > Assign Roles
```

将用户分配到相应角色。

## LDAP/AD 集成

### Active Directory 配置

1. 安装 Active Directory 插件
2. 配置安全域:

```
系统管理 > 安全 > 安全域 > Active Directory
```

配置参数:
- Domain: `example.com`
- Domain Controllers: `dc01.example.com:389`
- Bind DN: `CN=Jenkins,OU=Services,DC=example,DC=com`
- Bind Password: (服务账户密码)

3. 测试连接并保存

### OpenLDAP 配置

1. 安装 LDAP 插件
2. 配置安全域:

```
系统管理 > 安全 > 安全域 > LDAP
```

配置参数:
- Server: `ldap://ldap.example.com:389`
- Root DN: `dc=example,dc=com`
- User search base: `ou=people`
- User search filter: `uid={0}`
- Group search base: `ou=groups`

## API Token 管理

### 创建 API Token

1. 点击用户名 > 设置
2. 添加新 Token
3. 复制并安全保存 Token

### 使用 API Token

```bash
# 触发构建
curl -X POST "http://user:TOKEN@jenkins.example.com/job/my-job/build"

# 获取构建信息
curl "http://user:TOKEN@jenkins.example.com/job/my-job/lastBuild/api/json"
```

### Token 安全建议

1. 为每个用途创建独立 Token
2. 定期轮换 Token
3. 在用户离职时撤销其 Token
4. 使用最小权限原则

## 安全最佳实践

### 1. 启用 CSRF 保护

```
系统管理 > 安全 > 跨站请求伪造保护 > 启用
```

### 2. 启用代理兼容

如果使用反向代理：

```
系统管理 > 安全 > 跨站请求伪造保护 > 启用代理兼容
```

### 3. 禁用匿名访问

确保匿名用户没有任何权限。

### 4. 启用审计日志

安装 Audit Trail 插件，记录所有操作。

### 5. 定期审查权限

- 每月审查用户权限
- 及时删除离职员工账户
- 检查不再需要的凭据

## 故障排查

### 无法登录

1. 检查 LDAP/AD 连接
2. 查看 Jenkins 日志
3. 确认用户 DN 格式正确

### 权限不生效

1. 清除浏览器缓存
2. 重新登录
3. 检查角色分配是否正确
4. 验证 Pattern 正则表达式

### LDAP 连接失败

```bash
# 测试 LDAP 连接
ldapsearch -x -H ldap://ldap.example.com:389 \
  -D "cn=jenkins,ou=services,dc=example,dc=com" \
  -W -b "ou=people,dc=example,dc=com" "(uid=testuser)"
```

