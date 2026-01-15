# Jenkins GitLab 集成指南

## 概述

本指南详细介绍如何将 Jenkins 与 GitLab 进行集成，实现代码推送自动触发构建、MR 状态回写等功能。

## 必需插件

| 插件 | 说明 |
|------|------|
| gitlab-plugin | GitLab 基础集成 |
| gitlab-branch-source | GitLab 多分支流水线 |
| git | Git 支持 |
| git-client | Git 客户端 |

## 配置步骤

### 1. 创建 GitLab Access Token

1. 登录 GitLab
2. 进入 **User Settings** > **Access Tokens**
3. 创建新 Token：
   - **Name**: jenkins-integration
   - **Scopes**: api, read_user, read_repository, write_repository
   - **Expiration**: 设置合适的过期时间
4. 保存生成的 Token

### 2. 在 Jenkins 配置 GitLab 连接

#### 方式一：通过 UI 配置

1. 进入 **系统管理** > **系统配置**
2. 找到 **GitLab** 部分
3. 点击 **Add GitLab Server**：
   - **Connection name**: GitLab
   - **GitLab host URL**: https://gitlab.example.com
   - **Credentials**: 添加 GitLab API Token
4. 点击 **Test Connection** 验证
5. 保存

#### 方式二：使用 JCasC 配置

使用本目录的 `gitlab-config.yaml` 配置文件。

### 3. 配置凭据

在 Jenkins 中添加以下凭据：

| 类型 | ID | 用途 |
|------|-----|------|
| GitLab API Token | gitlab-api-token | API 调用、状态回写 |
| Username/Password | gitlab-user | HTTPS 克隆 |
| SSH Private Key | gitlab-ssh-key | SSH 克隆 |

### 4. 配置 Webhook

在 GitLab 项目中：

1. 进入 **Settings** > **Webhooks**
2. 添加 Webhook：
   - **URL**: `https://jenkins.example.com/project/JOB_NAME`
   - **Secret Token**: 在 Jenkins 任务中配置的 Token
   - **Trigger**: 
     - ✅ Push events
     - ✅ Merge request events
     - ✅ Tag push events
   - **SSL verification**: Enable
3. 点击 **Add webhook**
4. 点击 **Test** 验证

## 任务配置

### 多分支流水线（推荐）

1. 新建任务 > **多分支流水线**
2. **Branch Sources**:
   - 选择 **GitLab Project**
   - **Server**: 选择已配置的 GitLab 连接
   - **Owner**: 项目所属的用户或组
   - **Projects**: 选择项目
   - **Credentials**: 选择凭据
3. **Build Configuration**:
   - **Mode**: by Jenkinsfile
   - **Script Path**: Jenkinsfile
4. 保存

### 普通流水线

1. 新建任务 > **流水线**
2. **构建触发器**:
   - ✅ **Build when a change is pushed to GitLab**
   - 配置分支过滤
   - 生成 Secret Token
3. **流水线**:
   - **Definition**: Pipeline script from SCM
   - **SCM**: Git
   - **Repository URL**: GitLab 项目地址
   - **Credentials**: 选择凭据
   - **Branch**: */main
4. 保存

## Jenkinsfile 示例

### 基础示例

```groovy
pipeline {
    agent any
    
    options {
        gitLabConnection('GitLab')
    }
    
    stages {
        stage('Build') {
            steps {
                gitlabCommitStatus(name: 'build') {
                    sh 'npm install && npm run build'
                }
            }
        }
        
        stage('Test') {
            steps {
                gitlabCommitStatus(name: 'test') {
                    sh 'npm test'
                }
            }
        }
    }
    
    post {
        success {
            updateGitlabCommitStatus name: 'build', state: 'success'
        }
        failure {
            updateGitlabCommitStatus name: 'build', state: 'failed'
        }
    }
}
```

### MR 构建示例

```groovy
pipeline {
    agent any
    
    options {
        gitLabConnection('GitLab')
    }
    
    triggers {
        gitlab(
            triggerOnPush: true,
            triggerOnMergeRequest: true,
            branchFilterType: 'All',
            addNoteOnMergeRequest: true,
            addCiMessage: true
        )
    }
    
    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }
        
        stage('Build & Test') {
            steps {
                gitlabCommitStatus(name: 'jenkins') {
                    sh 'npm ci && npm test'
                }
            }
        }
        
        stage('Deploy') {
            when {
                branch 'main'
            }
            steps {
                sh 'npm run deploy'
            }
        }
    }
    
    post {
        success {
            addGitLabMRComment(comment: "✅ Jenkins 构建成功！[查看详情](${BUILD_URL})")
        }
        failure {
            addGitLabMRComment(comment: "❌ Jenkins 构建失败！[查看日志](${BUILD_URL}console)")
        }
    }
}
```

## 状态回写

### 提交状态

```groovy
// 设置提交状态
updateGitlabCommitStatus name: 'build', state: 'running'
updateGitlabCommitStatus name: 'build', state: 'success'
updateGitlabCommitStatus name: 'build', state: 'failed'

// 使用包装器自动设置状态
gitlabCommitStatus(name: 'test') {
    sh 'npm test'
}
```

### MR 评论

```groovy
// 添加 MR 评论
addGitLabMRComment(comment: "构建完成！版本: ${VERSION}")

// 接受 MR（自动合并）
acceptGitLabMR()
```

## 环境变量

GitLab 触发构建时可用的环境变量：

| 变量 | 说明 |
|------|------|
| `gitlabBranch` | 分支名称 |
| `gitlabSourceBranch` | MR 源分支 |
| `gitlabTargetBranch` | MR 目标分支 |
| `gitlabMergeRequestId` | MR ID |
| `gitlabMergeRequestIid` | MR IID（项目内 ID） |
| `gitlabMergeRequestTitle` | MR 标题 |
| `gitlabUserName` | 提交用户名 |
| `gitlabUserEmail` | 提交用户邮箱 |
| `gitlabSourceRepoURL` | 源仓库 URL |
| `gitlabActionType` | 触发动作类型 |

## 安全配置

### Webhook Secret

1. 在 Jenkins 任务中生成 Secret Token
2. 在 GitLab Webhook 中填入相同的 Token
3. Jenkins 会验证请求来源

### IP 白名单

在 Jenkins 安全设置中配置 GitLab IP 白名单：

```
系统管理 > 安全 > GitLab > 允许的 IP
```

### API Token 权限

建议使用最小权限原则：

| 用途 | 所需权限 |
|------|---------|
| 代码克隆 | read_repository |
| 状态回写 | api |
| Webhook 管理 | api |

## 故障排查

### Webhook 不触发

1. 检查 Webhook URL 是否正确
2. 检查 Secret Token 是否匹配
3. 查看 GitLab Webhook 最近事件
4. 检查 Jenkins 是否可从 GitLab 访问

### 状态回写失败

1. 检查 API Token 权限
2. 验证 GitLab 连接配置
3. 查看 Jenkins 日志

### 代码克隆失败

1. 检查凭据配置
2. 对于 SSH，确认公钥已添加到 GitLab
3. 对于 HTTPS，检查用户名密码

### 连接超时

```groovy
// 增加超时时间
gitLabConnection {
    gitLabConnection('GitLab')
    connectionTimeout(30)
    readTimeout(60)
}
```

## 最佳实践

1. **使用 SSH 密钥**：比用户名密码更安全
2. **分离凭据**：API Token 和克隆凭据分开
3. **分支保护**：main 分支仅允许通过 MR 合并
4. **自动化测试**：MR 必须通过测试才能合并
5. **状态回写**：及时更新构建状态到 GitLab
6. **定期轮换**：定期更新 Access Token

