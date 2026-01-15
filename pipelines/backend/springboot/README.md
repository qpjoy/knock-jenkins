# Spring Boot 项目 CI/CD 流水线

## 概述

本流水线为 Spring Boot 项目提供企业级 CI/CD 能力，支持 Maven/Gradle 构建，Docker 镜像构建，Kubernetes 部署。

## 流水线阶段

```
Checkout → Build → Test → SonarQube → OWASP → Package → Docker → K8s Deploy → Notify
```

### 各阶段说明

| 阶段 | 说明 | 触发条件 |
|------|------|---------|
| Checkout | 检出代码 | 始终 |
| Build | 编译项目 | 始终 |
| Unit Tests | 单元测试 + JaCoCo | 未跳过 |
| Integration Tests | 集成测试 | 未跳过 |
| SonarQube Analysis | 代码质量扫描 | main 分支 |
| OWASP Check | 依赖安全检查 | 手动开启 |
| Quality Gate | 质量门禁 | main 分支 |
| Package | 打包 JAR | 始终 |
| Build Docker Image | 构建镜像 | main/develop 分支 |
| Deploy to Kubernetes | K8s 部署 | 手动触发 |

## 使用方法

### 1. 项目要求

确保项目 `pom.xml` 包含以下依赖：

```xml
<!-- Spring Boot Actuator (健康检查) -->
<dependency>
    <groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-actuator</artifactId>
</dependency>

<!-- JaCoCo (代码覆盖率) -->
<plugin>
    <groupId>org.jacoco</groupId>
    <artifactId>jacoco-maven-plugin</artifactId>
    <version>0.8.11</version>
    <executions>
        <execution>
            <goals>
                <goal>prepare-agent</goal>
            </goals>
        </execution>
        <execution>
            <id>report</id>
            <phase>test</phase>
            <goals>
                <goal>report</goal>
            </goals>
        </execution>
    </executions>
</plugin>
```

### 2. 配置 Actuator

```yaml
# application.yml
management:
  endpoints:
    web:
      exposure:
        include: health,info,prometheus,metrics
  endpoint:
    health:
      show-details: always
      probes:
        enabled: true
  health:
    livenessstate:
      enabled: true
    readinessstate:
      enabled: true
```

### 3. 添加 Jenkinsfile

在项目根目录创建 `Jenkinsfile`：

```groovy
@Library('knock-jenkins-shared') _

springBootPipeline {
    appName = 'my-springboot-app'
    dockerRegistry = 'registry.example.com'
    kubernetesNamespace = 'production'
}
```

### 4. 配置凭据

| 凭据 ID | 类型 | 说明 |
|---------|------|------|
| docker-hub | Username/Password | Docker 仓库凭据 |
| sonarqube-token | Secret text | SonarQube Token |
| kubeconfig | Secret file | Kubernetes 配置文件 |
| deploy-ssh-key | SSH Private Key | SSH 部署密钥 |

## Docker 镜像

### 分层构建

使用 Spring Boot 分层特性优化镜像构建：

```bash
# 启用分层
java -Djarmode=layertools -jar app.jar list

# 输出:
# dependencies
# spring-boot-loader
# snapshot-dependencies
# application
```

### 构建镜像

```bash
docker build -t my-springboot-app:latest -f Dockerfile .
```

### 运行容器

```bash
docker run -d \
    --name my-springboot-app \
    -p 8080:8080 \
    -e SPRING_PROFILES_ACTIVE=production \
    -e JAVA_OPTS="-Xmx512m" \
    my-springboot-app:latest
```

## Kubernetes 部署

### 部署配置

使用提供的 `k8s-deployment.yaml`：

```bash
kubectl apply -f k8s-deployment.yaml
```

### 关键特性

| 特性 | 说明 |
|------|------|
| 滚动更新 | maxSurge: 1, maxUnavailable: 0 |
| 健康检查 | liveness, readiness, startup probes |
| 自动扩缩容 | HPA: 2-10 replicas |
| 资源限制 | CPU: 250m-1000m, Memory: 512Mi-1Gi |
| 反亲和性 | Pod 分散到不同节点 |
| PDB | 最少保持 1 个 Pod 可用 |

### 更新部署

```bash
# 更新镜像
kubectl set image deployment/springboot-app \
    springboot-app=registry.example.com/springboot-app:v2.0.0

# 查看状态
kubectl rollout status deployment/springboot-app

# 回滚
kubectl rollout undo deployment/springboot-app
```

## 测试配置

### 单元测试

使用 Surefire 插件：

```xml
<plugin>
    <groupId>org.apache.maven.plugins</groupId>
    <artifactId>maven-surefire-plugin</artifactId>
    <version>3.2.2</version>
    <configuration>
        <includes>
            <include>**/*Test.java</include>
            <include>**/*Tests.java</include>
        </includes>
    </configuration>
</plugin>
```

### 集成测试

使用 Failsafe 插件：

```xml
<plugin>
    <groupId>org.apache.maven.plugins</groupId>
    <artifactId>maven-failsafe-plugin</artifactId>
    <version>3.2.2</version>
    <executions>
        <execution>
            <goals>
                <goal>integration-test</goal>
                <goal>verify</goal>
            </goals>
        </execution>
    </executions>
    <configuration>
        <includes>
            <include>**/*IT.java</include>
            <include>**/*IntegrationTest.java</include>
        </includes>
    </configuration>
</plugin>
```

## SonarQube 配置

### Maven 配置

```xml
<plugin>
    <groupId>org.sonarsource.scanner.maven</groupId>
    <artifactId>sonar-maven-plugin</artifactId>
    <version>3.10.0.2594</version>
</plugin>
```

### 属性配置

```properties
# sonar-project.properties
sonar.projectKey=my-springboot-app
sonar.projectName=My Spring Boot App
sonar.java.source=17
sonar.java.binaries=target/classes
sonar.coverage.jacoco.xmlReportPaths=target/site/jacoco/jacoco.xml
```

## OWASP 依赖检查

### 配置插件

```xml
<plugin>
    <groupId>org.owasp</groupId>
    <artifactId>dependency-check-maven</artifactId>
    <version>9.0.6</version>
    <configuration>
        <failBuildOnCVSS>8</failBuildOnCVSS>
        <suppressionFiles>
            <suppressionFile>owasp-suppressions.xml</suppressionFile>
        </suppressionFiles>
    </configuration>
</plugin>
```

### 运行检查

```bash
mvn dependency-check:check
```

## 环境变量

| 变量 | 说明 | 默认值 |
|------|------|--------|
| SPRING_PROFILES_ACTIVE | 激活配置文件 | production |
| JAVA_OPTS | JVM 参数 | -Xms256m -Xmx512m |
| SERVER_PORT | 服务端口 | 8080 |
| SPRING_DATASOURCE_URL | 数据库连接 | - |

## 故障排查

### 构建失败

1. 检查 Java 版本 (需要 17+)
2. 检查 Maven 版本 (需要 3.8+)
3. 清理本地缓存: `mvn clean -U`

### 测试失败

1. 查看测试报告: `target/surefire-reports/`
2. 本地运行测试验证
3. 检查测试数据库配置

### Docker 构建失败

1. 检查 Dockerfile 语法
2. 确认 JAR 文件存在
3. 检查基础镜像版本

### K8s 部署失败

1. 检查镜像是否存在
2. 查看 Pod 日志: `kubectl logs -f pod/xxx`
3. 检查探针配置
4. 确认资源配额

