# 数据库部署

## PostgreSQL 高可用部署

### 使用 Helm 部署

```bash
helm repo add bitnami https://charts.bitnami.com/bitnami
helm repo update

helm install postgresql bitnami/postgresql \
  --namespace database \
  --create-namespace \
  -f postgresql/values.yaml
```

### 连接信息

```bash
# 主库 (读写)
postgresql-primary.database.svc.cluster.local:5432

# 从库 (只读)
postgresql-read.database.svc.cluster.local:5432
```

### 创建业务数据库和用户

```sql
-- 创建数据库
CREATE DATABASE production;
CREATE DATABASE staging;

-- 创建应用用户
CREATE USER app_user WITH PASSWORD 'secure-password';
GRANT ALL PRIVILEGES ON DATABASE production TO app_user;

-- 创建只读用户
CREATE USER readonly_user WITH PASSWORD 'readonly-password';
GRANT CONNECT ON DATABASE production TO readonly_user;
GRANT USAGE ON SCHEMA public TO readonly_user;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO readonly_user;

-- 创建备份用户
CREATE USER backup_user WITH PASSWORD 'backup-password' REPLICATION;
```

## Redis Cluster 部署

### Helm 部署

```bash
helm install redis bitnami/redis \
  --namespace database \
  -f redis/values.yaml
```

### Redis Values

```yaml
# redis/values.yaml
architecture: replication

master:
  resources:
    requests:
      cpu: "250m"
      memory: "512Mi"
    limits:
      cpu: "1"
      memory: "2Gi"
  persistence:
    enabled: true
    size: 20Gi

replica:
  replicaCount: 2
  resources:
    requests:
      cpu: "100m"
      memory: "256Mi"

auth:
  enabled: true
  password: "your-redis-password"

sentinel:
  enabled: true
  masterSet: mymaster
  quorum: 2

metrics:
  enabled: true
  serviceMonitor:
    enabled: true
```

## 数据库连接池 (PgBouncer)

```yaml
# pgbouncer-deployment.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: pgbouncer
  namespace: database
spec:
  replicas: 2
  selector:
    matchLabels:
      app: pgbouncer
  template:
    metadata:
      labels:
        app: pgbouncer
    spec:
      containers:
        - name: pgbouncer
          image: bitnami/pgbouncer:latest
          ports:
            - containerPort: 6432
          env:
            - name: POSTGRESQL_HOST
              value: "postgresql-primary"
            - name: POSTGRESQL_PORT
              value: "5432"
            - name: POSTGRESQL_DATABASE
              value: "production"
            - name: PGBOUNCER_DATABASE
              value: "production"
            - name: PGBOUNCER_POOL_MODE
              value: "transaction"
            - name: PGBOUNCER_MAX_CLIENT_CONN
              value: "1000"
            - name: PGBOUNCER_DEFAULT_POOL_SIZE
              value: "50"
          resources:
            requests:
              cpu: "100m"
              memory: "128Mi"
            limits:
              cpu: "500m"
              memory: "256Mi"
```

## 监控指标

### PostgreSQL 监控

```yaml
# postgresql-servicemonitor.yaml
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: postgresql
  namespace: monitoring
spec:
  selector:
    matchLabels:
      app.kubernetes.io/name: postgresql
  endpoints:
    - port: metrics
      interval: 30s
```

### 关键监控指标

| 指标 | 告警阈值 | 说明 |
|------|---------|------|
| pg_up | 0 | 数据库存活 |
| pg_replication_lag_seconds | > 30s | 复制延迟 |
| pg_stat_activity_count | > max_connections * 0.8 | 连接数 |
| pg_database_size_bytes | 接近磁盘容量 | 数据库大小 |

