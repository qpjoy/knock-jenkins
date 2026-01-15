/**
 * Docker 镜像构建和推送共享函数
 */

/**
 * 构建并推送 Docker 镜像
 * @param config 构建配置
 */
def call(Map config = [:]) {
    def imageName = config.imageName ?: "${JOB_NAME}"
    def tag = config.tag ?: "${BUILD_NUMBER}"
    def dockerfile = config.dockerfile ?: 'Dockerfile'
    def context = config.context ?: '.'
    def registry = config.registry ?: env.DOCKER_REGISTRY ?: 'docker.io'
    def credentialsId = config.credentialsId ?: 'docker-hub'
    def buildArgs = config.buildArgs ?: [:]
    def push = config.push != false
    def latest = config.latest != false
    
    def fullImageName = "${registry}/${imageName}"
    def imageTag = "${fullImageName}:${tag}"
    
    echo "Building Docker image: ${imageTag}"
    
    // 构建参数
    def buildArgsString = buildArgs.collect { k, v -> "--build-arg ${k}='${v}'" }.join(' ')
    
    // 构建镜像
    def image = docker.build(
        imageTag,
        "${buildArgsString} -f ${dockerfile} ${context}"
    )
    
    if (push) {
        echo "Pushing Docker image to ${registry}"
        
        docker.withRegistry("https://${registry}", credentialsId) {
            // 推送带版本号的镜像
            image.push()
            
            // 推送 latest 标签
            if (latest) {
                image.push('latest')
            }
            
            // 推送额外标签
            if (config.extraTags) {
                config.extraTags.each { extraTag ->
                    image.push(extraTag)
                }
            }
        }
    }
    
    // 返回镜像信息
    return [
        imageName: fullImageName,
        tag: tag,
        fullTag: imageTag,
        digest: getImageDigest(imageTag)
    ]
}

/**
 * 获取镜像 Digest
 */
def getImageDigest(String imageTag) {
    try {
        def digest = sh(
            script: "docker inspect --format='{{index .RepoDigests 0}}' ${imageTag} 2>/dev/null || echo ''",
            returnStdout: true
        ).trim()
        return digest
    } catch (Exception e) {
        return ''
    }
}

/**
 * 清理本地镜像
 */
def cleanup(Map config = [:]) {
    def imageName = config.imageName ?: "${JOB_NAME}"
    def keepLatest = config.keepLatest ?: 3
    
    echo "Cleaning up old Docker images for ${imageName}"
    
    try {
        sh """
            # 获取所有相关镜像，按创建时间排序
            docker images --filter "reference=*${imageName}*" --format "{{.ID}} {{.CreatedAt}}" | \
                sort -k2 -r | \
                tail -n +${keepLatest + 1} | \
                awk '{print \$1}' | \
                xargs -r docker rmi -f || true
            
            # 清理悬空镜像
            docker image prune -f || true
        """
    } catch (Exception e) {
        echo "Warning: Failed to cleanup images: ${e.message}"
    }
}

/**
 * 扫描镜像安全漏洞
 */
def scan(Map config = [:]) {
    def imageTag = config.imageTag
    def failOnCritical = config.failOnCritical ?: false
    def reportFile = config.reportFile ?: 'trivy-report.json'
    
    if (!imageTag) {
        error "imageTag is required for scanning"
    }
    
    echo "Scanning Docker image: ${imageTag}"
    
    try {
        sh """
            # 使用 Trivy 扫描
            docker run --rm \
                -v /var/run/docker.sock:/var/run/docker.sock \
                -v \$(pwd):/output \
                aquasec/trivy:latest image \
                --format json \
                --output /output/${reportFile} \
                ${imageTag}
        """
        
        // 解析报告
        def report = readJSON(file: reportFile)
        def criticalCount = 0
        def highCount = 0
        
        report.Results?.each { result ->
            result.Vulnerabilities?.each { vuln ->
                if (vuln.Severity == 'CRITICAL') criticalCount++
                if (vuln.Severity == 'HIGH') highCount++
            }
        }
        
        echo "Scan completed: ${criticalCount} CRITICAL, ${highCount} HIGH vulnerabilities"
        
        if (failOnCritical && criticalCount > 0) {
            error "Found ${criticalCount} critical vulnerabilities"
        }
        
        return [
            critical: criticalCount,
            high: highCount,
            reportFile: reportFile
        ]
        
    } catch (Exception e) {
        echo "Warning: Image scan failed: ${e.message}"
        return null
    }
}

/**
 * 多架构构建
 */
def buildMultiArch(Map config = [:]) {
    def imageName = config.imageName ?: "${JOB_NAME}"
    def tag = config.tag ?: "${BUILD_NUMBER}"
    def platforms = config.platforms ?: ['linux/amd64', 'linux/arm64']
    def dockerfile = config.dockerfile ?: 'Dockerfile'
    def context = config.context ?: '.'
    def registry = config.registry ?: env.DOCKER_REGISTRY
    def credentialsId = config.credentialsId ?: 'docker-hub'
    
    def fullImageName = "${registry}/${imageName}"
    
    echo "Building multi-arch Docker image for platforms: ${platforms.join(', ')}"
    
    docker.withRegistry("https://${registry}", credentialsId) {
        sh """
            # 创建 buildx 构建器
            docker buildx create --use --name multiarch-builder || true
            
            # 多架构构建并推送
            docker buildx build \
                --platform ${platforms.join(',')} \
                --tag ${fullImageName}:${tag} \
                --tag ${fullImageName}:latest \
                --push \
                -f ${dockerfile} \
                ${context}
        """
    }
    
    return [
        imageName: fullImageName,
        tag: tag,
        platforms: platforms
    ]
}

return this

