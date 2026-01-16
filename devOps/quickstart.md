# 快速启动指南

本指南帮助你快速搭建企业级 DevOps 环境。

## 前置条件

### 硬件要求 (最小配置)

- **K8s Master**: 3 台 (4核/8GB/100GB SSD)
- **K8s Worker**: 3 台 (8核/32GB/500GB SSD)
- **存储节点**: 1 台 (4核/16GB/2TB)

### 软件要求

- Ubuntu 22.04 LTS / CentOS 8+
- Docker 24+
- kubectl 1.29+
- Helm 3.12+

## 第一步：基础设施

### 1.1 安装 Kubernetes 集群

```bash
# 所有节点执行
cd kubernetes/cluster-setup
chmod +x prepare-node.sh
./prepare-node.sh

# Master 节点执行
kubeadm init \
  --control-plane-endpoint "k8s-api.company.com:6443" \
  --upload-certs \
  --pod-network-cidr=10.244.0.0/16

# 安装网络插件
kubectl apply -f https://raw.githubusercontent.com/projectcalico/calico/v3.26.1/manifests/calico.yaml
```

### 1.2 创建命名空间

```bash
kubectl apply -f kubernetes/namespaces.yaml
```

## 第二步：存储配置

### 2.1 部署 MinIO (对象存储)

```bash
cd storage/minio
docker-compose up -d

# 或使用 Helm 在 K8s 中部署
helm repo add minio https://charts.min.io/
helm install minio minio/minio \
  --namespace storage \
  --create-namespace \
  -f minio-values.yaml
```

### 2.2 配置存储类

```bash
kubectl apply -f kubernetes/storage-classes.yaml
```

## 第三步：监控系统

### 3.1 部署 Prometheus + Grafana

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update

helm install prometheus prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --create-namespace \
  -f monitoring/prometheus/values.yaml
```

### 3.2 配置告警规则

```bash
kubectl apply -f monitoring/prometheus/alerts.yaml
```

### 3.3 导入 Grafana 仪表盘

1. 访问 Grafana: `http://grafana.company.com`
2. 导入仪表盘 ID: 1860, 6417, 9614

## 第四步：日志系统

### 4.1 部署 Elasticsearch

```bash
helm repo add elastic https://helm.elastic.co
helm install elasticsearch elastic/elasticsearch \
  --namespace logging \
  --create-namespace \
  -f logging/elasticsearch/values.yaml
```

### 4.2 部署 Kibana

```bash
helm install kibana elastic/kibana \
  --namespace logging \
  -f logging/kibana/values.yaml
```

### 4.3 部署 Filebeat

```bash
kubectl apply -f logging/filebeat/daemonset.yaml
```

### 4.4 配置 ILM 策略

```bash
# 执行 ILM 配置
cd scripts/backup
./backup-elasticsearch.sh setup-ilm
./backup-elasticsearch.sh setup-slm
```

## 第五步：数据库

### 5.1 部署 PostgreSQL

```bash
helm repo add bitnami https://charts.bitnami.com/bitnami
helm install postgresql bitnami/postgresql \
  --namespace database \
  --create-namespace \
  -f database/postgresql/values.yaml
```

### 5.2 部署 Redis

```bash
helm install redis bitnami/redis \
  --namespace database \
  -f database/redis/values.yaml
```

## 第六步：CI/CD

### 6.1 部署 Jenkins (已有)

Jenkins 已在 `install/docker/` 目录配置，参考 Jenkins 安装文档。

### 6.2 部署 ArgoCD

```bash
kubectl create namespace argocd
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

# 获取初始密码
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d
```

### 6.3 配置 ArgoCD 应用

```bash
kubectl apply -f cicd/argocd/application.yaml
```

## 第七步：VPN 配置

### 7.1 部署 WireGuard

```bash
cd vpn/wireguard
docker-compose up -d
```

### 7.2 生成客户端配置

客户端配置文件自动生成在 `vpn/wireguard/config/peerX/` 目录。

## 第八步：安全配置

### 8.1 应用 Network Policies

```bash
kubectl apply -f security/network-policies.yaml
```

### 8.2 配置 RBAC

```bash
kubectl apply -f security/rbac.yaml
```

## 第九步：备份配置

### 9.1 配置 PostgreSQL 备份

```bash
# 创建 CronJob
kubectl apply -f backup/postgresql/cronjob.yaml
```

### 9.2 配置 Elasticsearch 快照

```bash
# 注册 S3 仓库
./scripts/backup/backup-elasticsearch.sh register s3_backup backup-bucket minio.company.com

# 测试快照
./scripts/backup/backup-elasticsearch.sh snapshot
```

## 验证清单

- [ ] Kubernetes 集群正常运行
- [ ] 所有节点 Ready
- [ ] Prometheus 可以访问
- [ ] Grafana 仪表盘正常
- [ ] Elasticsearch 集群绿色
- [ ] Kibana 可以访问
- [ ] PostgreSQL 主从正常
- [ ] Redis 集群正常
- [ ] ArgoCD 可以访问
- [ ] VPN 连接正常
- [ ] 备份任务正常执行

## 常用运维命令

```bash
# 检查集群状态
kubectl get nodes
kubectl get pods --all-namespaces

# 检查服务健康
./scripts/maintenance/health-check.sh all

# 手动执行备份
./scripts/backup/backup-postgresql.sh full
./scripts/backup/backup-elasticsearch.sh snapshot

# 查看日志
kubectl logs -f deployment/backend-api -n production

# 进入容器
kubectl exec -it deployment/backend-api -n production -- /bin/sh

# 扩缩容
kubectl scale deployment backend-api --replicas=5 -n production
```

## 故障排查

### 问题：Pod 一直 Pending

```bash
# 检查事件
kubectl describe pod <pod-name> -n <namespace>

# 检查资源
kubectl top nodes
kubectl describe node <node-name>
```

### 问题：服务无法访问

```bash
# 检查 Service
kubectl get svc -n <namespace>
kubectl describe svc <service-name> -n <namespace>

# 检查 Endpoints
kubectl get endpoints -n <namespace>

# 检查 Ingress
kubectl describe ingress <ingress-name> -n <namespace>
```

### 问题：数据库连接失败

```bash
# 检查数据库 Pod
kubectl get pods -n database

# 检查网络策略
kubectl get networkpolicy -n database
kubectl describe networkpolicy -n database
```

## 联系支持

- 运维团队: ops@company.com
- 紧急电话: 400-xxx-xxxx

