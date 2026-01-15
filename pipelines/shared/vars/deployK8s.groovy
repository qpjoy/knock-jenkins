/**
 * Kubernetes 部署共享函数
 */

/**
 * 部署到 Kubernetes
 * @param config 部署配置
 */
def call(Map config = [:]) {
    def namespace = config.namespace ?: 'default'
    def deployment = config.deployment ?: "${JOB_NAME}"
    def container = config.container ?: deployment
    def image = config.image
    def tag = config.tag ?: "${BUILD_NUMBER}"
    def kubeconfig = config.kubeconfig ?: 'kubeconfig'
    def timeout = config.timeout ?: 300
    def replicas = config.replicas
    
    if (!image) {
        error "image is required for Kubernetes deployment"
    }
    
    def fullImage = "${image}:${tag}"
    
    echo "Deploying ${fullImage} to namespace ${namespace}"
    
    withCredentials([file(credentialsId: kubeconfig, variable: 'KUBECONFIG')]) {
        // 更新镜像
        sh """
            kubectl set image deployment/${deployment} \
                ${container}=${fullImage} \
                -n ${namespace}
        """
        
        // 调整副本数（如果指定）
        if (replicas) {
            sh """
                kubectl scale deployment/${deployment} \
                    --replicas=${replicas} \
                    -n ${namespace}
            """
        }
        
        // 等待部署完成
        sh """
            kubectl rollout status deployment/${deployment} \
                -n ${namespace} \
                --timeout=${timeout}s
        """
        
        // 获取部署状态
        def status = sh(
            script: """
                kubectl get deployment/${deployment} \
                    -n ${namespace} \
                    -o jsonpath='{.status.availableReplicas}'
            """,
            returnStdout: true
        ).trim()
        
        echo "Deployment completed. Available replicas: ${status}"
    }
    
    return [
        namespace: namespace,
        deployment: deployment,
        image: fullImage,
        status: 'success'
    ]
}

/**
 * 回滚部署
 */
def rollback(Map config = [:]) {
    def namespace = config.namespace ?: 'default'
    def deployment = config.deployment ?: "${JOB_NAME}"
    def kubeconfig = config.kubeconfig ?: 'kubeconfig'
    def revision = config.revision  // 不指定则回滚到上一个版本
    
    echo "Rolling back deployment ${deployment} in namespace ${namespace}"
    
    withCredentials([file(credentialsId: kubeconfig, variable: 'KUBECONFIG')]) {
        def cmd = "kubectl rollout undo deployment/${deployment} -n ${namespace}"
        if (revision) {
            cmd += " --to-revision=${revision}"
        }
        
        sh cmd
        
        // 等待回滚完成
        sh """
            kubectl rollout status deployment/${deployment} \
                -n ${namespace} \
                --timeout=300s
        """
    }
    
    echo "Rollback completed"
}

/**
 * 获取部署历史
 */
def history(Map config = [:]) {
    def namespace = config.namespace ?: 'default'
    def deployment = config.deployment ?: "${JOB_NAME}"
    def kubeconfig = config.kubeconfig ?: 'kubeconfig'
    
    withCredentials([file(credentialsId: kubeconfig, variable: 'KUBECONFIG')]) {
        sh """
            kubectl rollout history deployment/${deployment} -n ${namespace}
        """
    }
}

/**
 * 应用 YAML 配置
 */
def apply(Map config = [:]) {
    def namespace = config.namespace ?: 'default'
    def files = config.files ?: []
    def directory = config.directory
    def kubeconfig = config.kubeconfig ?: 'kubeconfig'
    def dryRun = config.dryRun ?: false
    
    withCredentials([file(credentialsId: kubeconfig, variable: 'KUBECONFIG')]) {
        def dryRunFlag = dryRun ? '--dry-run=client' : ''
        
        if (directory) {
            sh "kubectl apply -f ${directory}/ -n ${namespace} ${dryRunFlag}"
        }
        
        files.each { file ->
            sh "kubectl apply -f ${file} -n ${namespace} ${dryRunFlag}"
        }
    }
}

/**
 * 使用 Helm 部署
 */
def helm(Map config = [:]) {
    def release = config.release ?: "${JOB_NAME}"
    def chart = config.chart
    def namespace = config.namespace ?: 'default'
    def values = config.values ?: []
    def set = config.set ?: [:]
    def kubeconfig = config.kubeconfig ?: 'kubeconfig'
    def timeout = config.timeout ?: '5m'
    def wait = config.wait != false
    
    if (!chart) {
        error "chart is required for Helm deployment"
    }
    
    echo "Deploying Helm chart ${chart} as ${release}"
    
    withCredentials([file(credentialsId: kubeconfig, variable: 'KUBECONFIG')]) {
        def valuesArgs = values.collect { "-f ${it}" }.join(' ')
        def setArgs = set.collect { k, v -> "--set ${k}=${v}" }.join(' ')
        def waitFlag = wait ? '--wait' : ''
        
        sh """
            helm upgrade --install ${release} ${chart} \
                --namespace ${namespace} \
                --create-namespace \
                ${valuesArgs} \
                ${setArgs} \
                --timeout ${timeout} \
                ${waitFlag}
        """
    }
    
    return [
        release: release,
        chart: chart,
        namespace: namespace
    ]
}

/**
 * 获取服务 URL
 */
def getServiceUrl(Map config = [:]) {
    def namespace = config.namespace ?: 'default'
    def service = config.service ?: "${JOB_NAME}"
    def kubeconfig = config.kubeconfig ?: 'kubeconfig'
    
    withCredentials([file(credentialsId: kubeconfig, variable: 'KUBECONFIG')]) {
        def nodePort = sh(
            script: """
                kubectl get svc ${service} -n ${namespace} \
                    -o jsonpath='{.spec.ports[0].nodePort}' 2>/dev/null || echo ''
            """,
            returnStdout: true
        ).trim()
        
        def loadBalancerIP = sh(
            script: """
                kubectl get svc ${service} -n ${namespace} \
                    -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || echo ''
            """,
            returnStdout: true
        ).trim()
        
        def clusterIP = sh(
            script: """
                kubectl get svc ${service} -n ${namespace} \
                    -o jsonpath='{.spec.clusterIP}'
            """,
            returnStdout: true
        ).trim()
        
        if (loadBalancerIP) {
            return "http://${loadBalancerIP}"
        } else if (nodePort) {
            return "http://NODE_IP:${nodePort}"
        } else {
            return "http://${clusterIP}"
        }
    }
}

/**
 * 健康检查
 */
def healthCheck(Map config = [:]) {
    def namespace = config.namespace ?: 'default'
    def deployment = config.deployment ?: "${JOB_NAME}"
    def kubeconfig = config.kubeconfig ?: 'kubeconfig'
    def retries = config.retries ?: 30
    def interval = config.interval ?: 10
    
    echo "Performing health check for ${deployment}"
    
    withCredentials([file(credentialsId: kubeconfig, variable: 'KUBECONFIG')]) {
        for (int i = 0; i < retries; i++) {
            def ready = sh(
                script: """
                    kubectl get deployment/${deployment} -n ${namespace} \
                        -o jsonpath='{.status.conditions[?(@.type=="Available")].status}'
                """,
                returnStdout: true
            ).trim()
            
            if (ready == 'True') {
                echo "Health check passed!"
                return true
            }
            
            echo "Waiting for deployment to be ready... (${i + 1}/${retries})"
            sleep(interval)
        }
        
        error "Health check failed after ${retries} retries"
    }
}

return this

