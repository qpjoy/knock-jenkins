# Spring Boot 项目 Dockerfile
# 多阶段构建，优化镜像大小和启动速度

# ==================== 构建阶段 ====================
FROM maven:3.9-eclipse-temurin-17 AS builder

# 设置工作目录
WORKDIR /app

# 复制 POM 文件，利用 Docker 缓存
COPY pom.xml .
COPY .mvn .mvn
COPY mvnw .

# 下载依赖（独立层，利用缓存）
RUN mvn dependency:go-offline -B

# 复制源代码
COPY src ./src

# 构建应用
RUN mvn package -DskipTests -B

# 解压 JAR 文件（用于分层构建）
RUN mkdir -p target/extracted && \
    java -Djarmode=layertools -jar target/*.jar extract --destination target/extracted

# ==================== 生产阶段 ====================
FROM eclipse-temurin:17-jre-alpine AS production

# 设置环境变量
ENV TZ=Asia/Shanghai
ENV JAVA_OPTS="-Xms256m -Xmx512m -XX:+UseG1GC -XX:MaxGCPauseMillis=100"
ENV SPRING_PROFILES_ACTIVE=production

# 安装必要工具
RUN apk add --no-cache tzdata curl

# 创建非 root 用户
RUN addgroup -g 1001 -S spring && \
    adduser -S spring -u 1001 -G spring

# 设置工作目录
WORKDIR /app

# 使用分层复制（利用 Spring Boot 分层特性）
COPY --from=builder --chown=spring:spring /app/target/extracted/dependencies/ ./
COPY --from=builder --chown=spring:spring /app/target/extracted/spring-boot-loader/ ./
COPY --from=builder --chown=spring:spring /app/target/extracted/snapshot-dependencies/ ./
COPY --from=builder --chown=spring:spring /app/target/extracted/application/ ./

# 切换到非 root 用户
USER spring

# 暴露端口
EXPOSE 8080

# 健康检查
HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
    CMD curl -f http://localhost:8080/actuator/health || exit 1

# 启动命令（使用分层启动器）
ENTRYPOINT ["sh", "-c", "java ${JAVA_OPTS} org.springframework.boot.loader.launch.JarLauncher"]

