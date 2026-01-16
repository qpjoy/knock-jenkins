# 日志系统部署 (ELK Stack)

## 架构设计

```
┌─────────────────────────────────────────────────────────────────┐
│                          Kibana                                  │
│                       (日志可视化)                               │
└─────────────────────────────────────────────────────────────────┘
                              │
┌─────────────────────────────────────────────────────────────────┐
│                       Elasticsearch                              │
│                      (日志存储/搜索)                             │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐             │
│  │   Hot Node  │  │  Warm Node  │  │  Cold Node  │             │
│  │   (SSD)     │  │   (HDD)     │  │  (Archive)  │             │
│  │   7 天      │  │   30 天     │  │   90 天+    │             │
│  └─────────────┘  └─────────────┘  └─────────────┘             │
└─────────────────────────────────────────────────────────────────┘
                              ▲
                              │
┌─────────────────────────────────────────────────────────────────┐
│                        Logstash                                  │
│                    (日志处理/转换)                               │
└─────────────────────────────────────────────────────────────────┘
          ▲                   ▲                   ▲
          │                   │                   │
┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐
│    Filebeat     │  │    Filebeat     │  │    Filebeat     │
│   (Worker 1)    │  │   (Worker 2)    │  │   (Worker 3)    │
└─────────────────┘  └─────────────────┘  └─────────────────┘
```

## Elasticsearch 集群部署

### 节点规划

| 节点 | 角色 | 磁盘类型 | 存储周期 |
|------|------|---------|---------|
| es-hot-1/2/3 | Hot + Master | NVMe SSD | 0-7 天 |
| es-warm-1/2 | Warm + Data | SATA SSD | 7-30 天 |
| es-cold-1 | Cold | HDD | 30-90 天 |

### Helm 部署

```bash
helm repo add elastic https://helm.elastic.co
helm repo update

# 部署 Elasticsearch
helm install elasticsearch elastic/elasticsearch \
  --namespace logging \
  -f elasticsearch-values.yaml
```

### Elasticsearch Values

```yaml
# elasticsearch-values.yaml
clusterName: "company-logs"
nodeGroup: "hot"

roles:
  - master
  - data_hot
  - data_content
  - ingest

replicas: 3

resources:
  requests:
    cpu: "1"
    memory: "4Gi"
  limits:
    cpu: "2"
    memory: "8Gi"

volumeClaimTemplate:
  accessModes: ["ReadWriteOnce"]
  storageClassName: "fast-ssd"
  resources:
    requests:
      storage: 500Gi

esConfig:
  elasticsearch.yml: |
    cluster.name: company-logs
    node.attr.box_type: hot
    xpack.security.enabled: true
    xpack.security.transport.ssl.enabled: true

extraEnvs:
  - name: ELASTIC_PASSWORD
    valueFrom:
      secretKeyRef:
        name: elasticsearch-credentials
        key: password
```

### ILM 策略 (索引生命周期管理)

```json
PUT _ilm/policy/logs-policy
{
  "policy": {
    "phases": {
      "hot": {
        "min_age": "0ms",
        "actions": {
          "rollover": {
            "max_size": "50gb",
            "max_age": "1d"
          },
          "set_priority": {
            "priority": 100
          }
        }
      },
      "warm": {
        "min_age": "7d",
        "actions": {
          "allocate": {
            "require": {
              "box_type": "warm"
            }
          },
          "forcemerge": {
            "max_num_segments": 1
          },
          "set_priority": {
            "priority": 50
          }
        }
      },
      "cold": {
        "min_age": "30d",
        "actions": {
          "allocate": {
            "require": {
              "box_type": "cold"
            }
          },
          "set_priority": {
            "priority": 0
          }
        }
      },
      "delete": {
        "min_age": "90d",
        "actions": {
          "delete": {}
        }
      }
    }
  }
}
```

## Filebeat 部署

```yaml
# filebeat-daemonset.yaml
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: filebeat
  namespace: logging
spec:
  selector:
    matchLabels:
      app: filebeat
  template:
    metadata:
      labels:
        app: filebeat
    spec:
      serviceAccountName: filebeat
      containers:
        - name: filebeat
          image: docker.elastic.co/beats/filebeat:8.11.0
          args: ["-c", "/etc/filebeat.yml", "-e"]
          env:
            - name: ELASTICSEARCH_HOST
              value: "elasticsearch-master:9200"
            - name: ELASTICSEARCH_USERNAME
              value: "elastic"
            - name: ELASTICSEARCH_PASSWORD
              valueFrom:
                secretKeyRef:
                  name: elasticsearch-credentials
                  key: password
            - name: NODE_NAME
              valueFrom:
                fieldRef:
                  fieldPath: spec.nodeName
          volumeMounts:
            - name: config
              mountPath: /etc/filebeat.yml
              subPath: filebeat.yml
            - name: data
              mountPath: /usr/share/filebeat/data
            - name: varlog
              mountPath: /var/log
            - name: varlibdockercontainers
              mountPath: /var/lib/docker/containers
              readOnly: true
      volumes:
        - name: config
          configMap:
            name: filebeat-config
        - name: data
          hostPath:
            path: /var/lib/filebeat-data
        - name: varlog
          hostPath:
            path: /var/log
        - name: varlibdockercontainers
          hostPath:
            path: /var/lib/docker/containers
```

### Filebeat 配置

```yaml
# filebeat-config.yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: filebeat-config
  namespace: logging
data:
  filebeat.yml: |
    filebeat.autodiscover:
      providers:
        - type: kubernetes
          hints.enabled: true
          hints.default_config:
            type: container
            paths:
              - /var/log/containers/*${data.kubernetes.container.id}.log

    processors:
      - add_kubernetes_metadata:
          host: ${NODE_NAME}
          matchers:
            - logs_path:
                logs_path: "/var/log/containers/"
      - drop_event:
          when:
            or:
              - equals:
                  kubernetes.namespace: "kube-system"
              - equals:
                  kubernetes.namespace: "logging"

    output.elasticsearch:
      hosts: ['${ELASTICSEARCH_HOST}']
      username: ${ELASTICSEARCH_USERNAME}
      password: ${ELASTICSEARCH_PASSWORD}
      index: "logs-%{[kubernetes.namespace]}-%{+yyyy.MM.dd}"

    setup.template:
      name: "logs"
      pattern: "logs-*"
      settings:
        index.number_of_shards: 3
        index.number_of_replicas: 1

    setup.ilm:
      enabled: true
      policy_name: "logs-policy"
```

## Kibana 部署

```yaml
# kibana-values.yaml
elasticsearchHosts: "http://elasticsearch-master:9200"

resources:
  requests:
    cpu: "500m"
    memory: "1Gi"
  limits:
    cpu: "1"
    memory: "2Gi"

ingress:
  enabled: true
  hosts:
    - host: kibana.company.com
      paths:
        - path: /

kibanaConfig:
  kibana.yml: |
    server.name: kibana
    server.host: "0.0.0.0"
    elasticsearch.hosts: ["http://elasticsearch-master:9200"]
    elasticsearch.username: "elastic"
    elasticsearch.password: "${ELASTICSEARCH_PASSWORD}"
    xpack.security.enabled: true
    i18n.locale: "zh-CN"
```

## Logstash 配置 (可选)

```yaml
# logstash-pipeline.yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: logstash-pipeline
  namespace: logging
data:
  logstash.conf: |
    input {
      beats {
        port => 5044
      }
    }

    filter {
      if [kubernetes][namespace] == "production" {
        grok {
          match => { "message" => "%{TIMESTAMP_ISO8601:timestamp} %{LOGLEVEL:level} %{GREEDYDATA:msg}" }
        }
        date {
          match => [ "timestamp", "ISO8601" ]
        }
      }

      if [kubernetes][labels][app] =~ /nginx/ {
        grok {
          match => { "message" => '%{IPORHOST:client_ip} - - \[%{HTTPDATE:timestamp}\] "%{WORD:method} %{URIPATHPARAM:request} HTTP/%{NUMBER:http_version}" %{NUMBER:status} %{NUMBER:bytes}' }
        }
      }
    }

    output {
      elasticsearch {
        hosts => ["elasticsearch-master:9200"]
        user => "elastic"
        password => "${ELASTICSEARCH_PASSWORD}"
        index => "logs-%{[kubernetes][namespace]}-%{+YYYY.MM.dd}"
      }
    }
```

