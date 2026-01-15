# React 项目 Dockerfile
# 多阶段构建，使用 Nginx 托管静态资源

# ==================== 构建阶段 ====================
FROM node:20-alpine AS builder

# 设置工作目录
WORKDIR /app

# 安装 pnpm (可选)
RUN npm install -g pnpm

# 复制依赖文件
COPY package*.json ./
COPY pnpm-lock.yaml* ./
COPY yarn.lock* ./

# 安装依赖
RUN if [ -f pnpm-lock.yaml ]; then \
        pnpm install --frozen-lockfile; \
    elif [ -f yarn.lock ]; then \
        yarn install --frozen-lockfile; \
    else \
        npm ci --prefer-offline; \
    fi

# 复制源代码
COPY . .

# 构建参数
ARG REACT_APP_API_URL
ARG REACT_APP_CDN_URL
ARG VITE_API_URL
ARG VITE_CDN_URL

# 设置环境变量
ENV REACT_APP_API_URL=${REACT_APP_API_URL}
ENV REACT_APP_CDN_URL=${REACT_APP_CDN_URL}
ENV VITE_API_URL=${VITE_API_URL}
ENV VITE_CDN_URL=${VITE_CDN_URL}

# 构建应用
RUN npm run build

# ==================== 生产阶段 ====================
FROM nginx:alpine AS production

# 安装必要工具
RUN apk add --no-cache tzdata

# 设置时区
ENV TZ=Asia/Shanghai

# 创建非 root 用户
RUN addgroup -g 1001 -S nginx-group && \
    adduser -S nginx-user -u 1001 -G nginx-group

# 复制 Nginx 配置
COPY nginx.conf /etc/nginx/nginx.conf

# 复制构建产物
# Create React App 输出到 build/
# Vite 输出到 dist/
COPY --from=builder /app/build /usr/share/nginx/html
# 或者 COPY --from=builder /app/dist /usr/share/nginx/html

# 设置权限
RUN chown -R nginx-user:nginx-group /usr/share/nginx/html && \
    chown -R nginx-user:nginx-group /var/cache/nginx && \
    chown -R nginx-user:nginx-group /var/log/nginx && \
    touch /var/run/nginx.pid && \
    chown -R nginx-user:nginx-group /var/run/nginx.pid

# 暴露端口
EXPOSE 80

# 健康检查
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD wget --no-verbose --tries=1 --spider http://localhost:80/health || exit 1

# 切换到非 root 用户
USER nginx-user

# 启动 Nginx
CMD ["nginx", "-g", "daemon off;"]

