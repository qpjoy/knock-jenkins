#!/bin/bash
# =====================================================
# 系统健康检查脚本
# 检查所有关键服务状态
# =====================================================

set -e

# =====================================================
# 配置
# =====================================================
# Kubernetes
K8S_CONTEXT="${K8S_CONTEXT:-default}"

# PostgreSQL
PG_HOST="${PG_HOST:-postgresql-primary.database.svc.cluster.local}"
PG_PORT="${PG_PORT:-5432}"
PG_USER="${PG_USER:-postgres}"

# Redis
REDIS_HOST="${REDIS_HOST:-redis-master.database.svc.cluster.local}"
REDIS_PORT="${REDIS_PORT:-6379}"

# Elasticsearch
ES_HOST="${ES_HOST:-elasticsearch-master.logging.svc.cluster.local:9200}"

# 告警
DINGTALK_WEBHOOK="${DINGTALK_WEBHOOK:-}"

# 颜色
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

# =====================================================
# 工具函数
# =====================================================
print_status() {
    local status=$1
    local service=$2
    local message=$3
    
    if [ "$status" == "OK" ]; then
        echo -e "${GREEN}✓${NC} $service: $message"
    elif [ "$status" == "WARN" ]; then
        echo -e "${YELLOW}!${NC} $service: $message"
    else
        echo -e "${RED}✗${NC} $service: $message"
    fi
}

send_alert() {
    local level=$1
    local service=$2
    local message=$3
    
    if [ -n "$DINGTALK_WEBHOOK" ]; then
        local icon=""
        if [ "$level" == "critical" ]; then
            icon="❌"
        else
            icon="⚠️"
        fi
        
        curl -s -X POST "$DINGTALK_WEBHOOK" \
            -H 'Content-Type: application/json' \
            -d "{
                \"msgtype\": \"markdown\",
                \"markdown\": {
                    \"title\": \"${icon} 健康检查告警\",
                    \"text\": \"### ${icon} 健康检查告警\n- **服务**: ${service}\n- **状态**: ${level}\n- **消息**: ${message}\n- **时间**: $(date '+%Y-%m-%d %H:%M:%S')\"
                }
            }" > /dev/null
    fi
}

# =====================================================
# Kubernetes 检查
# =====================================================
check_kubernetes() {
    echo ""
    echo "=== Kubernetes 集群状态 ==="
    
    # 检查 API Server
    if kubectl cluster-info &> /dev/null; then
        print_status "OK" "API Server" "正常运行"
    else
        print_status "FAIL" "API Server" "无法连接"
        send_alert "critical" "Kubernetes API Server" "无法连接 API Server"
        return 1
    fi
    
    # 检查节点状态
    local not_ready_nodes=$(kubectl get nodes --no-headers | grep -v " Ready" | wc -l)
    if [ "$not_ready_nodes" -eq 0 ]; then
        local total_nodes=$(kubectl get nodes --no-headers | wc -l)
        print_status "OK" "Nodes" "所有 $total_nodes 个节点正常"
    else
        print_status "FAIL" "Nodes" "$not_ready_nodes 个节点异常"
        send_alert "critical" "Kubernetes Nodes" "$not_ready_nodes 个节点状态异常"
    fi
    
    # 检查系统 Pod
    local failed_pods=$(kubectl get pods -n kube-system --no-headers | grep -v "Running\|Completed" | wc -l)
    if [ "$failed_pods" -eq 0 ]; then
        print_status "OK" "System Pods" "所有系统 Pod 正常"
    else
        print_status "WARN" "System Pods" "$failed_pods 个系统 Pod 异常"
        send_alert "warning" "Kubernetes System Pods" "$failed_pods 个系统 Pod 状态异常"
    fi
    
    # 检查 PVC
    local pending_pvc=$(kubectl get pvc --all-namespaces --no-headers | grep -v "Bound" | wc -l)
    if [ "$pending_pvc" -eq 0 ]; then
        print_status "OK" "PVC" "所有 PVC 已绑定"
    else
        print_status "WARN" "PVC" "$pending_pvc 个 PVC 未绑定"
    fi
}

# =====================================================
# PostgreSQL 检查
# =====================================================
check_postgresql() {
    echo ""
    echo "=== PostgreSQL 状态 ==="
    
    # 连接检查
    if PGPASSWORD="$PG_PASSWORD" pg_isready -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" &> /dev/null; then
        print_status "OK" "Connection" "连接正常"
    else
        print_status "FAIL" "Connection" "无法连接"
        send_alert "critical" "PostgreSQL" "无法连接数据库"
        return 1
    fi
    
    # 连接数检查
    local conn_info=$(PGPASSWORD="$PG_PASSWORD" psql -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -t -c \
        "SELECT numbackends, (SELECT setting FROM pg_settings WHERE name='max_connections') FROM pg_stat_database WHERE datname = current_database()" 2>/dev/null)
    
    if [ -n "$conn_info" ]; then
        local current_conn=$(echo "$conn_info" | awk '{print $1}')
        local max_conn=$(echo "$conn_info" | awk '{print $3}')
        local conn_ratio=$((current_conn * 100 / max_conn))
        
        if [ "$conn_ratio" -lt 80 ]; then
            print_status "OK" "Connections" "$current_conn / $max_conn ($conn_ratio%)"
        else
            print_status "WARN" "Connections" "$current_conn / $max_conn ($conn_ratio%) - 连接数过高"
            send_alert "warning" "PostgreSQL" "连接数使用率 $conn_ratio%"
        fi
    fi
    
    # 复制延迟检查
    local replication_lag=$(PGPASSWORD="$PG_PASSWORD" psql -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -t -c \
        "SELECT COALESCE(MAX(EXTRACT(EPOCH FROM (now() - pg_last_xact_replay_timestamp()))), 0) FROM pg_stat_replication" 2>/dev/null | tr -d ' ')
    
    if [ -n "$replication_lag" ] && [ "$replication_lag" != "" ]; then
        if (( $(echo "$replication_lag < 30" | bc -l) )); then
            print_status "OK" "Replication" "延迟 ${replication_lag}s"
        else
            print_status "WARN" "Replication" "延迟 ${replication_lag}s - 复制延迟过高"
            send_alert "warning" "PostgreSQL Replication" "复制延迟 ${replication_lag} 秒"
        fi
    fi
}

# =====================================================
# Redis 检查
# =====================================================
check_redis() {
    echo ""
    echo "=== Redis 状态 ==="
    
    # 连接检查
    if redis-cli -h "$REDIS_HOST" -p "$REDIS_PORT" -a "$REDIS_PASSWORD" ping 2>/dev/null | grep -q "PONG"; then
        print_status "OK" "Connection" "连接正常"
    else
        print_status "FAIL" "Connection" "无法连接"
        send_alert "critical" "Redis" "无法连接 Redis"
        return 1
    fi
    
    # 内存使用
    local memory_info=$(redis-cli -h "$REDIS_HOST" -p "$REDIS_PORT" -a "$REDIS_PASSWORD" INFO memory 2>/dev/null)
    local used_memory=$(echo "$memory_info" | grep "used_memory_human" | cut -d: -f2 | tr -d '\r')
    local max_memory=$(echo "$memory_info" | grep "maxmemory_human" | cut -d: -f2 | tr -d '\r')
    
    if [ -n "$used_memory" ]; then
        print_status "OK" "Memory" "使用 $used_memory / $max_memory"
    fi
    
    # 连接数
    local clients=$(redis-cli -h "$REDIS_HOST" -p "$REDIS_PORT" -a "$REDIS_PASSWORD" INFO clients 2>/dev/null | grep "connected_clients" | cut -d: -f2 | tr -d '\r')
    if [ -n "$clients" ]; then
        print_status "OK" "Clients" "$clients 个连接"
    fi
}

# =====================================================
# Elasticsearch 检查
# =====================================================
check_elasticsearch() {
    echo ""
    echo "=== Elasticsearch 状态 ==="
    
    local auth=""
    if [ -n "$ES_PASSWORD" ]; then
        auth="-u elastic:${ES_PASSWORD}"
    fi
    
    # 集群健康
    local health=$(curl -s $auth "http://${ES_HOST}/_cluster/health")
    local status=$(echo "$health" | jq -r '.status')
    local nodes=$(echo "$health" | jq -r '.number_of_nodes')
    
    if [ "$status" == "green" ]; then
        print_status "OK" "Cluster" "健康 ($nodes 个节点)"
    elif [ "$status" == "yellow" ]; then
        print_status "WARN" "Cluster" "黄色状态 - 副本分片未分配"
        send_alert "warning" "Elasticsearch" "集群状态为黄色"
    else
        print_status "FAIL" "Cluster" "红色状态 - 主分片未分配"
        send_alert "critical" "Elasticsearch" "集群状态为红色"
    fi
    
    # 磁盘使用
    local disk_info=$(curl -s $auth "http://${ES_HOST}/_cat/allocation?format=json")
    echo "$disk_info" | jq -r '.[] | "\(.node): \(.disk.used)/\(.disk.total) (\(.disk.percent)%)"' | while read line; do
        local percent=$(echo "$line" | grep -oE '[0-9]+%' | tr -d '%')
        if [ "$percent" -lt 85 ]; then
            print_status "OK" "Disk" "$line"
        else
            print_status "WARN" "Disk" "$line - 磁盘空间不足"
        fi
    done
    
    # JVM 堆内存
    local jvm_info=$(curl -s $auth "http://${ES_HOST}/_nodes/stats/jvm")
    local heap_percent=$(echo "$jvm_info" | jq -r '.nodes | to_entries[0].value.jvm.mem.heap_used_percent')
    if [ "$heap_percent" -lt 85 ]; then
        print_status "OK" "JVM Heap" "${heap_percent}%"
    else
        print_status "WARN" "JVM Heap" "${heap_percent}% - 内存使用过高"
        send_alert "warning" "Elasticsearch JVM" "堆内存使用率 ${heap_percent}%"
    fi
}

# =====================================================
# 备份状态检查
# =====================================================
check_backups() {
    echo ""
    echo "=== 备份状态 ==="
    
    # PostgreSQL 备份
    local pg_backup_time=$(kubectl get jobs -n database -l job-name=postgresql-backup --sort-by=.status.startTime -o jsonpath='{.items[-1].status.completionTime}' 2>/dev/null)
    if [ -n "$pg_backup_time" ]; then
        local backup_age=$(( ($(date +%s) - $(date -d "$pg_backup_time" +%s)) / 3600 ))
        if [ "$backup_age" -lt 48 ]; then
            print_status "OK" "PostgreSQL Backup" "最后备份: $backup_age 小时前"
        else
            print_status "WARN" "PostgreSQL Backup" "最后备份: $backup_age 小时前 - 备份过期"
            send_alert "warning" "PostgreSQL Backup" "备份已 $backup_age 小时未执行"
        fi
    else
        print_status "WARN" "PostgreSQL Backup" "未找到备份记录"
    fi
    
    # Elasticsearch 快照
    if [ -n "$ES_HOST" ]; then
        local auth=""
        if [ -n "$ES_PASSWORD" ]; then
            auth="-u elastic:${ES_PASSWORD}"
        fi
        
        local last_snapshot=$(curl -s $auth "http://${ES_HOST}/_snapshot/s3_backup/_all" | jq -r '.snapshots | sort_by(.start_time) | .[-1].snapshot // "none"')
        if [ "$last_snapshot" != "none" ]; then
            print_status "OK" "ES Snapshot" "最新快照: $last_snapshot"
        else
            print_status "WARN" "ES Snapshot" "未找到快照"
        fi
    fi
}

# =====================================================
# 生成报告
# =====================================================
generate_report() {
    echo ""
    echo "==========================================="
    echo "       系统健康检查报告"
    echo "       $(date '+%Y-%m-%d %H:%M:%S')"
    echo "==========================================="
    
    check_kubernetes
    check_postgresql
    check_redis
    check_elasticsearch
    check_backups
    
    echo ""
    echo "==========================================="
    echo "                检查完成"
    echo "==========================================="
}

# =====================================================
# 主函数
# =====================================================
main() {
    local component=${1:-all}
    
    case $component in
        k8s|kubernetes)
            check_kubernetes
            ;;
        pg|postgresql)
            check_postgresql
            ;;
        redis)
            check_redis
            ;;
        es|elasticsearch)
            check_elasticsearch
            ;;
        backup)
            check_backups
            ;;
        all)
            generate_report
            ;;
        *)
            echo "Usage: $0 {all|kubernetes|postgresql|redis|elasticsearch|backup}"
            exit 1
            ;;
    esac
}

main "$@"

