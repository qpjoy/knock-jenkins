# Jenkins 共享库

## 概述

本共享库提供了可复用的 Pipeline 函数，简化 Jenkinsfile 编写。

## 安装

### 1. 配置共享库

在 Jenkins 中配置全局共享库：

1. **系统管理** > **系统配置**
2. 找到 **Global Pipeline Libraries**
3. 添加库：
   - **Name**: knock-jenkins-shared
   - **Default version**: main
   - **Retrieval method**: Modern SCM
   - **Source Code Management**: Git
   - **Repository URL**: https://github.com/your-org/knock-jenkins.git
   - **Library Path**: pipelines/shared

### 2. 使用共享库

在 Jenkinsfile 中引用：

```groovy
@Library('knock-jenkins-shared') _

pipeline {
    agent any
    stages {
        stage('Build') {
            steps {
                // 使用共享库函数
            }
        }
    }
}
```

## 可用函数

### notify - 统一通知

发送构建通知到钉钉、企业微信、邮件等渠道。

#### 基本用法

```groovy
// 发送默认通知
notify()

// 发送成功通知
notify.success()

// 发送失败通知
notify.failure()

// 自定义通知
notify(
    channel: 'dingtalk',
    title: '部署完成',
    message: '应用已部署到生产环境',
    robot: 'my-robot-id'
)
```

#### 参数说明

| 参数 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| channel | String | dingtalk | 通知渠道 (dingtalk/weixin/email/slack) |
| title | String | 自动生成 | 通知标题 |
| message | String | 自动生成 | 通知内容 |
| status | String | 构建状态 | SUCCESS/FAILURE/UNSTABLE |
| robot | String | dingding-robot | 机器人凭据 ID |
| at | List | [] | @的用户 (钉钉) |

### buildDocker - Docker 构建

构建和推送 Docker 镜像。

#### 基本用法

```groovy
// 基本构建
def image = buildDocker(
    imageName: 'my-app',
    tag: '1.0.0'
)

// 完整配置
def image = buildDocker(
    imageName: 'my-app',
    tag: '1.0.0',
    dockerfile: 'Dockerfile.prod',
    context: '.',
    registry: 'registry.example.com',
    credentialsId: 'docker-hub',
    buildArgs: [
        'NODE_ENV': 'production'
    ],
    push: true,
    latest: true,
    extraTags: ['stable']
)

echo "Image: ${image.fullTag}"
```

#### 参数说明

| 参数 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| imageName | String | JOB_NAME | 镜像名称 |
| tag | String | BUILD_NUMBER | 镜像标签 |
| dockerfile | String | Dockerfile | Dockerfile 路径 |
| context | String | . | 构建上下文 |
| registry | String | docker.io | Docker 仓库地址 |
| credentialsId | String | docker-hub | 凭据 ID |
| buildArgs | Map | {} | 构建参数 |
| push | Boolean | true | 是否推送 |
| latest | Boolean | true | 是否推送 latest 标签 |
| extraTags | List | [] | 额外标签 |

#### 辅助函数

```groovy
// 清理旧镜像
buildDocker.cleanup(
    imageName: 'my-app',
    keepLatest: 5
)

// 扫描镜像安全漏洞
def result = buildDocker.scan(
    imageTag: 'my-app:1.0.0',
    failOnCritical: true
)

// 多架构构建
buildDocker.buildMultiArch(
    imageName: 'my-app',
    platforms: ['linux/amd64', 'linux/arm64']
)
```

### deployK8s - Kubernetes 部署

部署应用到 Kubernetes 集群。

#### 基本用法

```groovy
// 基本部署
deployK8s(
    namespace: 'production',
    deployment: 'my-app',
    image: 'registry.example.com/my-app',
    tag: '1.0.0'
)

// 完整配置
deployK8s(
    namespace: 'production',
    deployment: 'my-app',
    container: 'app',
    image: 'registry.example.com/my-app',
    tag: '1.0.0',
    kubeconfig: 'kubeconfig-prod',
    timeout: 600,
    replicas: 3
)
```

#### 参数说明

| 参数 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| namespace | String | default | K8s 命名空间 |
| deployment | String | JOB_NAME | Deployment 名称 |
| container | String | deployment | 容器名称 |
| image | String | 必需 | 镜像地址 |
| tag | String | BUILD_NUMBER | 镜像标签 |
| kubeconfig | String | kubeconfig | kubeconfig 凭据 ID |
| timeout | Integer | 300 | 部署超时（秒） |
| replicas | Integer | null | 副本数 |

#### 辅助函数

```groovy
// 回滚
deployK8s.rollback(
    namespace: 'production',
    deployment: 'my-app',
    revision: 5  // 可选，不指定则回滚到上一版本
)

// 查看历史
deployK8s.history(
    namespace: 'production',
    deployment: 'my-app'
)

// 应用 YAML
deployK8s.apply(
    namespace: 'production',
    files: ['deployment.yaml', 'service.yaml'],
    dryRun: false
)

// Helm 部署
deployK8s.helm(
    release: 'my-app',
    chart: './charts/my-app',
    namespace: 'production',
    values: ['values-prod.yaml'],
    set: [
        'image.tag': '1.0.0'
    ]
)

// 健康检查
deployK8s.healthCheck(
    namespace: 'production',
    deployment: 'my-app',
    retries: 30,
    interval: 10
)

// 获取服务 URL
def url = deployK8s.getServiceUrl(
    namespace: 'production',
    service: 'my-app'
)
```

## 完整示例

### NestJS 项目

```groovy
@Library('knock-jenkins-shared') _

pipeline {
    agent any
    
    environment {
        APP_NAME = 'nestjs-api'
        REGISTRY = 'registry.example.com'
    }
    
    stages {
        stage('Build') {
            steps {
                sh 'npm ci && npm run build'
            }
        }
        
        stage('Test') {
            steps {
                sh 'npm test'
            }
        }
        
        stage('Docker') {
            steps {
                script {
                    def image = buildDocker(
                        imageName: APP_NAME,
                        registry: REGISTRY
                    )
                    env.IMAGE_TAG = image.fullTag
                }
            }
        }
        
        stage('Deploy') {
            when { branch 'main' }
            steps {
                script {
                    deployK8s(
                        namespace: 'production',
                        deployment: APP_NAME,
                        image: "${REGISTRY}/${APP_NAME}",
                        tag: BUILD_NUMBER
                    )
                }
            }
        }
    }
    
    post {
        success {
            notify.success(
                message: "版本 ${BUILD_NUMBER} 已部署到生产环境"
            )
        }
        failure {
            notify.failure()
        }
    }
}
```

### React 项目

```groovy
@Library('knock-jenkins-shared') _

pipeline {
    agent any
    
    environment {
        APP_NAME = 'react-web'
        REGISTRY = 'registry.example.com'
    }
    
    stages {
        stage('Install') {
            steps {
                sh 'npm ci'
            }
        }
        
        stage('Build') {
            steps {
                sh 'npm run build'
            }
        }
        
        stage('Docker') {
            steps {
                script {
                    buildDocker(
                        imageName: APP_NAME,
                        registry: REGISTRY,
                        buildArgs: [
                            'REACT_APP_API_URL': 'https://api.example.com'
                        ]
                    )
                }
            }
        }
        
        stage('Deploy') {
            steps {
                script {
                    deployK8s.helm(
                        release: APP_NAME,
                        chart: './helm',
                        set: [
                            'image.tag': BUILD_NUMBER
                        ]
                    )
                }
            }
        }
    }
    
    post {
        always {
            notify(
                channel: 'dingtalk',
                additionalInfo: [
                    "> 预览地址: https://${APP_NAME}.example.com"
                ]
            )
        }
    }
}
```

## 扩展共享库

### 添加新函数

1. 在 `vars/` 目录创建新文件，如 `myFunction.groovy`
2. 实现 `call` 方法：

```groovy
def call(Map config = [:]) {
    // 实现逻辑
}
```

3. 提交代码后即可使用

### 测试函数

```groovy
// Jenkinsfile
@Library('knock-jenkins-shared@feature/my-function') _

pipeline {
    agent any
    stages {
        stage('Test') {
            steps {
                myFunction(param: 'value')
            }
        }
    }
}
```

