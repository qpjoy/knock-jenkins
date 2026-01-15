
```bash
## Jenkins Reset
docker-compose down -v
docker rm -f jenkins jenkins-docker 2>$null
docker volume rm jenkins-data jenkins-docker-certs 2>$null
```

# 集成gitlab


## 配置步骤
### 第一步：在 GitLab 创建 Access Token
1. 登录 GitLab: http://localhost
2. 点击右上角头像 → Preferences
3. 左侧菜单 → Access Tokens
4. 创建新 Token：
- Token name: jenkins
- Expiration date: 设置一年后
- Scopes: 勾选 api, read_repository, write_repository
5. 点击 Create personal access token
6. 复制并保存 Token（只显示一次！）

### 第二步：在 Jenkins 安装 GitLab 插件
1. 打开 Jenkins: http://localhost:8080
2. Manage Jenkins → Plugins → Available plugins
3. 搜索并安装：
- GitLab Plugin
- Git (如果没装)
- Credentials
4. 安装完成后重启 Jenkins

### 第三步：在 Jenkins 添加 GitLab 凭据
1. Manage Jenkins → Credentials
2. 点击 (global) → Add Credentials
3. 配置：
- Kind: GitLab API token
- Scope: Global
- API token: 粘贴刚才复制的 GitLab Token
- ID: gitlab-token
- Description: GitLab API Token
4. 点击 Create
### 第四步：配置 GitLab 连接
1. Manage Jenkins → System
2. 找到 GitLab 部分
3. 点击 Add GitLab Server：
- Connection name: GitLab
- GitLab host URL: http://host.docker.internal (Windows/Mac Docker 访问宿主机)
- Credentials: 选择刚创建的 gitlab-token
4. 点击 Test Connection
5. 如果显示 "Success"，点击 Save
> ⚠️ 如果 host.docker.internal 不work，尝试用你的本机 IP（如 http://192.168.x.x）
第五步：创建测试任务
1. 在首页New Item → 输入名称 test-gitlab → 选择 Pipeline → OK
2. 配置：
- 勾选 GitLab Connection → 选择 GitLab
- Pipeline → Definition: Pipeline script
- 输入测试脚本：
```jenkins
pipeline {
    agent any
    stages {
        stage('Test') {
            steps {
                echo 'Jenkins + GitLab integration works!'
                sh 'git --version'
            }
        }
    }
}
```
3. Save → Build Now

### 第六步：配置 GitLab Webhook（可选）
让 GitLab 代码推送自动触发 Jenkins 构建：
1. 在 Jenkins 任务配置中，找到 Build Triggers
2. 勾选 Build when a change is pushed to GitLab
3. 复制 GitLab webhook URL
4. 在 GitLab 项目中：Settings → Webhooks
5. 添加 URL: http://host.docker.internal:8080/project/test-gitlab
6. 勾选 Push events
7. Add webhook