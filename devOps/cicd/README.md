# CI/CD 完整流程

## 流程概览

```
┌─────────┐    ┌─────────┐    ┌─────────┐    ┌─────────┐    ┌─────────┐
│ GitLab  │───▶│ Jenkins │───▶│ Harbor  │───▶│ ArgoCD  │───▶│   K8s   │
│  代码   │    │   CI    │    │  镜像   │    │   CD    │    │  部署   │
└─────────┘    └─────────┘    └─────────┘    └─────────┘    └─────────┘
```

## Jenkins CI 流程

### 标准化 Jenkinsfile

```groovy
// Jenkinsfile
pipeline {
    agent {
        kubernetes {
            yaml '''
                apiVersion: v1
                kind: Pod
                spec:
                  containers:
                  - name: maven
                    image: maven:3.9-eclipse-temurin-17
                    command: ['sleep']
                    args: ['infinity']
                  - name: docker
                    image: docker:24-dind
                    securityContext:
                      privileged: true
                  - name: kubectl
                    image: bitnami/kubectl:latest
                    command: ['sleep']
                    args: ['infinity']
            '''
        }
    }

    environment {
        HARBOR_URL = 'harbor.company.com'
        IMAGE_NAME = "${HARBOR_URL}/library/${JOB_NAME}"
        IMAGE_TAG = "${BUILD_NUMBER}-${GIT_COMMIT[0..7]}"
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Build & Test') {
            steps {
                container('maven') {
                    sh 'mvn clean package -DskipTests=false'
                }
            }
            post {
                always {
                    junit '**/target/surefire-reports/*.xml'
                    jacoco()
                }
            }
        }

        stage('SonarQube Analysis') {
            steps {
                container('maven') {
                    withSonarQubeEnv('SonarQube') {
                        sh 'mvn sonar:sonar'
                    }
                }
            }
        }

        stage('Quality Gate') {
            steps {
                timeout(time: 5, unit: 'MINUTES') {
                    waitForQualityGate abortPipeline: true
                }
            }
        }

        stage('Build Image') {
            steps {
                container('docker') {
                    sh "docker build -t ${IMAGE_NAME}:${IMAGE_TAG} ."
                }
            }
        }

        stage('Push Image') {
            steps {
                container('docker') {
                    withCredentials([usernamePassword(
                        credentialsId: 'harbor-credentials',
                        usernameVariable: 'HARBOR_USER',
                        passwordVariable: 'HARBOR_PASS'
                    )]) {
                        sh """
                            echo ${HARBOR_PASS} | docker login ${HARBOR_URL} -u ${HARBOR_USER} --password-stdin
                            docker push ${IMAGE_NAME}:${IMAGE_TAG}
                            docker tag ${IMAGE_NAME}:${IMAGE_TAG} ${IMAGE_NAME}:latest
                            docker push ${IMAGE_NAME}:latest
                        """
                    }
                }
            }
        }

        stage('Update GitOps Repo') {
            when { branch 'main' }
            steps {
                container('kubectl') {
                    withCredentials([usernamePassword(
                        credentialsId: 'gitlab-credentials',
                        usernameVariable: 'GIT_USER',
                        passwordVariable: 'GIT_PASS'
                    )]) {
                        sh """
                            git clone https://${GIT_USER}:${GIT_PASS}@gitlab.company.com/devops/gitops-config.git
                            cd gitops-config
                            sed -i 's|image:.*|image: ${IMAGE_NAME}:${IMAGE_TAG}|' apps/${JOB_NAME}/deployment.yaml
                            git add .
                            git commit -m "Update ${JOB_NAME} to ${IMAGE_TAG}"
                            git push
                        """
                    }
                }
            }
        }
    }

    post {
        success {
            dingtalk(
                robot: 'dingtalk-webhook',
                type: 'MARKDOWN',
                title: '✅ 构建成功',
                text: [
                    "### ✅ ${JOB_NAME} 构建成功",
                    "- 版本: ${IMAGE_TAG}",
                    "- 分支: ${GIT_BRANCH}",
                    "- [查看详情](${BUILD_URL})"
                ]
            )
        }
        failure {
            dingtalk(
                robot: 'dingtalk-webhook',
                type: 'MARKDOWN',
                title: '❌ 构建失败',
                text: [
                    "### ❌ ${JOB_NAME} 构建失败",
                    "- 分支: ${GIT_BRANCH}",
                    "- [查看日志](${BUILD_URL}console)"
                ]
            )
        }
    }
}
```

## ArgoCD GitOps 部署

### 安装 ArgoCD

```bash
kubectl create namespace argocd
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

# 获取初始密码
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d
```

### 应用配置

```yaml
# argocd-application.yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: production-apps
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://gitlab.company.com/devops/gitops-config.git
    targetRevision: HEAD
    path: apps/production
  destination:
    server: https://kubernetes.default.svc
    namespace: production
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
      - CreateNamespace=true
```

### GitOps 仓库结构

```
gitops-config/
├── apps/
│   ├── production/
│   │   ├── backend-api/
│   │   │   ├── deployment.yaml
│   │   │   ├── service.yaml
│   │   │   └── ingress.yaml
│   │   └── frontend-web/
│   │       ├── deployment.yaml
│   │       ├── service.yaml
│   │       └── ingress.yaml
│   ├── staging/
│   │   └── ...
│   └── development/
│       └── ...
├── base/
│   ├── configmaps/
│   ├── secrets/
│   └── rbac/
└── kustomization.yaml
```

## Harbor 镜像仓库

### Helm 部署

```bash
helm repo add harbor https://helm.goharbor.io
helm install harbor harbor/harbor \
  --namespace harbor \
  --create-namespace \
  -f harbor-values.yaml
```

### Harbor Values

```yaml
# harbor-values.yaml
expose:
  type: ingress
  ingress:
    hosts:
      core: harbor.company.com
    className: nginx

persistence:
  enabled: true
  persistentVolumeClaim:
    registry:
      storageClass: "nfs-storage"
      size: 500Gi

harborAdminPassword: "your-admin-password"

# 镜像清理策略
gc:
  schedule: "0 2 * * *"  # 每天凌晨2点

# 漏洞扫描
trivy:
  enabled: true
```

## 完整 DevOps 流程图

```
开发人员
    │
    ▼ git push
┌─────────────────────────────────────────────────────────────┐
│                        GitLab                                │
│  ┌─────────┐  ┌─────────┐  ┌─────────┐                     │
│  │ feature │  │ develop │  │  main   │                     │
│  └────┬────┘  └────┬────┘  └────┬────┘                     │
└───────│───────────│────────────│────────────────────────────┘
        │           │            │
        ▼           ▼            ▼
┌─────────────────────────────────────────────────────────────┐
│                       Jenkins CI                             │
│  feature → 构建 + 单元测试                                   │
│  develop → 构建 + 测试 + SonarQube + 部署到 staging         │
│  main    → 构建 + 测试 + SonarQube + 推送镜像 + 更新 GitOps │
└─────────────────────────────────────────────────────────────┘
                            │
                            ▼
┌─────────────────────────────────────────────────────────────┐
│                       Harbor                                 │
│              存储 Docker 镜像 + 漏洞扫描                     │
└─────────────────────────────────────────────────────────────┘
                            │
                            ▼
┌─────────────────────────────────────────────────────────────┐
│                       ArgoCD                                 │
│         监听 GitOps 仓库变更，自动同步到 Kubernetes         │
└─────────────────────────────────────────────────────────────┘
                            │
                            ▼
┌─────────────────────────────────────────────────────────────┐
│                     Kubernetes                               │
│  ┌───────────┐  ┌───────────┐  ┌───────────┐               │
│  │development│  │  staging  │  │production │               │
│  └───────────┘  └───────────┘  └───────────┘               │
└─────────────────────────────────────────────────────────────┘
```

