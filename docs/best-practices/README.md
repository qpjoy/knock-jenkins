# Jenkins 最佳实践

## 流水线最佳实践

### 1. 使用声明式流水线

```groovy
// ✅ 推荐：声明式流水线
pipeline {
    agent any
    stages {
        stage('Build') {
            steps {
                sh 'npm run build'
            }
        }
    }
}

// ❌ 避免：脚本式流水线（除非必要）
node {
    stage('Build') {
        sh 'npm run build'
    }
}
```

### 2. 使用共享库

```groovy
// ✅ 使用共享库复用代码
@Library('my-shared-library') _

pipeline {
    agent any
    stages {
        stage('Build') {
            steps {
                buildMyApp()
            }
        }
    }
}

// ❌ 避免：每个项目重复相同代码
```

### 3. 并行执行

```groovy
// ✅ 并行执行独立任务
stage('Test') {
    parallel {
        stage('Unit Test') {
            steps { sh 'npm run test:unit' }
        }
        stage('E2E Test') {
            steps { sh 'npm run test:e2e' }
        }
        stage('Lint') {
            steps { sh 'npm run lint' }
        }
    }
}
```

### 4. 使用 when 条件

```groovy
// ✅ 按条件执行阶段
stage('Deploy to Production') {
    when {
        allOf {
            branch 'main'
            not { changeRequest() }
        }
    }
    steps {
        deploy()
    }
}
```

### 5. 参数化构建

```groovy
// ✅ 使用参数控制构建行为
parameters {
    choice(name: 'ENVIRONMENT', choices: ['dev', 'staging', 'prod'])
    booleanParam(name: 'SKIP_TESTS', defaultValue: false)
    string(name: 'VERSION', defaultValue: '')
}
```

### 6. 环境变量管理

```groovy
// ✅ 使用 environment 块
environment {
    APP_NAME = 'my-app'
    VERSION = readMavenPom().getVersion()
    DOCKER_IMAGE = "${REGISTRY}/${APP_NAME}:${VERSION}"
}

// ✅ 使用凭据
environment {
    AWS_CREDENTIALS = credentials('aws-credentials')
    DOCKER_CREDS = credentials('docker-hub')
}
```

### 7. 超时和重试

```groovy
// ✅ 设置超时防止任务挂起
options {
    timeout(time: 30, unit: 'MINUTES')
}

// ✅ 关键步骤添加重试
stage('Deploy') {
    steps {
        retry(3) {
            sh 'kubectl apply -f deployment.yaml'
        }
    }
}
```

### 8. 清理资源

```groovy
// ✅ 使用 post 块清理
post {
    always {
        cleanWs()
        sh 'docker system prune -f'
    }
    success {
        archiveArtifacts artifacts: 'dist/**'
    }
    failure {
        emailext subject: 'Build Failed', body: '...'
    }
}
```

## 安全最佳实践

### 1. 凭据管理

```groovy
// ✅ 使用 Jenkins 凭据存储敏感信息
withCredentials([
    usernamePassword(credentialsId: 'db-creds', usernameVariable: 'DB_USER', passwordVariable: 'DB_PASS'),
    string(credentialsId: 'api-key', variable: 'API_KEY')
]) {
    sh 'my-script.sh'
}

// ❌ 避免：硬编码密码
environment {
    DB_PASSWORD = 'mysecretpassword'  // 危险！
}
```

### 2. 最小权限原则

- 用户只授予必要权限
- 使用 Role-based Strategy
- 定期审查权限

### 3. 安全扫描

```groovy
// ✅ 集成安全扫描
stage('Security Scan') {
    parallel {
        stage('OWASP') {
            steps {
                sh 'mvn dependency-check:check'
            }
        }
        stage('Image Scan') {
            steps {
                sh 'trivy image my-app:latest'
            }
        }
    }
}
```

### 4. 审计日志

- 安装 Audit Trail 插件
- 记录所有配置变更
- 定期审查日志

## 性能最佳实践

### 1. 使用构建代理

```groovy
// ✅ 使用标签选择合适的代理
pipeline {
    agent {
        label 'docker && linux'
    }
}

// ✅ 使用 Docker 作为代理
pipeline {
    agent {
        docker {
            image 'node:20-alpine'
            args '-v /npm-cache:/root/.npm'
        }
    }
}
```

### 2. 缓存依赖

```groovy
// ✅ 缓存 npm 依赖
options {
    buildDiscarder(logRotator(numToKeepStr: '10'))
}

environment {
    NPM_CONFIG_CACHE = '/var/jenkins_home/.npm-cache'
}

// ✅ 缓存 Maven 依赖
agent {
    docker {
        image 'maven:3.9-jdk-17'
        args '-v maven-cache:/root/.m2'
    }
}
```

### 3. 增量构建

```groovy
// ✅ 仅在相关文件变更时重新构建
stage('Build Frontend') {
    when {
        changeset 'frontend/**'
    }
    steps {
        dir('frontend') {
            sh 'npm run build'
        }
    }
}
```

### 4. 工作空间管理

```groovy
// ✅ 及时清理工作空间
post {
    always {
        cleanWs(
            cleanWhenSuccess: true,
            cleanWhenFailure: false,
            deleteDirs: true
        )
    }
}
```

### 5. 限制并发构建

```groovy
// ✅ 避免资源竞争
options {
    disableConcurrentBuilds()
}

// 或使用 throttle
options {
    throttleJobProperty(
        categories: ['my-category'],
        maxConcurrentPerNode: 2,
        maxConcurrentTotal: 5
    )
}
```

## 维护最佳实践

### 1. 定期备份

```bash
# 备份脚本
#!/bin/bash
BACKUP_DIR="/backup/jenkins"
DATE=$(date +%Y%m%d)

# 停止 Jenkins（可选，确保一致性）
# systemctl stop jenkins

# 备份 JENKINS_HOME
tar czf ${BACKUP_DIR}/jenkins-${DATE}.tar.gz /var/lib/jenkins

# 保留最近 7 天的备份
find ${BACKUP_DIR} -name "jenkins-*.tar.gz" -mtime +7 -delete
```

### 2. 插件管理

- 定期更新插件
- 测试环境先验证
- 使用固定版本

```groovy
// plugins.txt
git:5.2.1
pipeline-stage-view:2.33
```

### 3. 监控告警

```groovy
// ✅ 监控构建趋势
// 安装 Prometheus Metrics 插件
// 配置 Grafana 仪表盘
```

### 4. 日志管理

```groovy
// ✅ 控制日志大小
options {
    buildDiscarder(logRotator(
        numToKeepStr: '20',
        daysToKeepStr: '30',
        artifactNumToKeepStr: '5'
    ))
}
```

### 5. 文档维护

- 记录自定义配置
- 更新 Jenkinsfile 注释
- 维护变更日志

## 代码质量最佳实践

### 1. 代码审查

```groovy
// ✅ MR 合并前必须通过 CI
stage('Quality Gate') {
    steps {
        waitForQualityGate abortPipeline: true
    }
}
```

### 2. 测试覆盖率

```groovy
// ✅ 设置覆盖率门槛
stage('Coverage Check') {
    steps {
        sh 'npm run test:cov'
        
        // 检查覆盖率
        script {
            def coverage = readJSON file: 'coverage/coverage-summary.json'
            if (coverage.total.lines.pct < 80) {
                error "Coverage ${coverage.total.lines.pct}% is below 80%"
            }
        }
    }
}
```

### 3. 代码规范

```groovy
// ✅ 强制代码规范检查
stage('Lint') {
    steps {
        sh 'npm run lint'
    }
    post {
        failure {
            error 'Code style check failed'
        }
    }
}
```

## 部署最佳实践

### 1. 蓝绿部署

```groovy
stage('Blue-Green Deploy') {
    steps {
        script {
            // 部署到蓝环境
            sh 'kubectl apply -f blue-deployment.yaml'
            
            // 健康检查
            sh 'kubectl rollout status deployment/app-blue'
            
            // 切换流量
            sh 'kubectl apply -f switch-to-blue.yaml'
            
            // 清理旧环境
            sh 'kubectl delete -f green-deployment.yaml'
        }
    }
}
```

### 2. 金丝雀发布

```groovy
stage('Canary Deploy') {
    steps {
        script {
            // 部署金丝雀版本
            sh 'kubectl apply -f canary-deployment.yaml'
            
            // 10% 流量
            sh 'kubectl apply -f canary-traffic-10.yaml'
            
            // 监控
            sleep(time: 10, unit: 'MINUTES')
            
            // 检查错误率
            def errorRate = checkErrorRate()
            if (errorRate < 0.01) {
                // 增加流量
                sh 'kubectl apply -f canary-traffic-50.yaml'
            } else {
                // 回滚
                sh 'kubectl delete -f canary-deployment.yaml'
                error 'Canary deployment failed'
            }
        }
    }
}
```

### 3. 回滚策略

```groovy
// ✅ 保留上一个成功版本
post {
    success {
        sh 'docker tag app:${BUILD_NUMBER} app:last-success'
    }
}

// ✅ 快速回滚
stage('Rollback') {
    when {
        expression { params.ROLLBACK }
    }
    steps {
        sh 'kubectl rollout undo deployment/my-app'
    }
}
```

## 总结

| 类别 | 核心实践 |
|------|---------|
| 流水线 | 声明式、共享库、并行、条件执行 |
| 安全 | 凭据管理、最小权限、安全扫描 |
| 性能 | 构建代理、缓存、增量构建 |
| 维护 | 备份、插件管理、监控 |
| 质量 | 代码审查、覆盖率、规范检查 |
| 部署 | 蓝绿、金丝雀、回滚策略 |

