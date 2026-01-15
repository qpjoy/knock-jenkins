/**
 * 统一通知函数
 * 支持钉钉、企业微信、邮件等多种通知方式
 */

/**
 * 发送构建通知
 * @param config 通知配置
 */
def call(Map config = [:]) {
    def status = config.status ?: currentBuild.result ?: 'SUCCESS'
    def channel = config.channel ?: 'dingtalk'
    def title = config.title ?: getDefaultTitle(status)
    def message = config.message ?: getDefaultMessage(status)
    
    switch (channel) {
        case 'dingtalk':
            sendDingtalk(title, message, status, config)
            break
        case 'weixin':
        case 'wxwork':
            sendWxwork(message, status, config)
            break
        case 'email':
            sendEmail(title, message, config)
            break
        case 'slack':
            sendSlack(message, status, config)
            break
        default:
            echo "Unknown notification channel: ${channel}"
    }
}

/**
 * 发送钉钉通知
 */
def sendDingtalk(String title, String message, String status, Map config) {
    def robotId = config.robot ?: 'dingding-robot'
    def emoji = getStatusEmoji(status)
    
    def text = [
        "### ${emoji} ${title}",
        "",
        message,
        "",
        "---",
        "> 构建号: #${BUILD_NUMBER}",
        "> 触发者: ${getBuildUser()}",
        "> 耗时: ${currentBuild.durationString}",
        "> [查看详情](${BUILD_URL})"
    ]
    
    if (config.additionalInfo) {
        text.addAll(config.additionalInfo)
    }
    
    try {
        dingtalk(
            robot: robotId,
            type: 'MARKDOWN',
            title: "${emoji} ${title}",
            text: text,
            at: config.at ?: []
        )
    } catch (Exception e) {
        echo "Failed to send DingTalk notification: ${e.message}"
    }
}

/**
 * 发送企业微信通知
 */
def sendWxwork(String message, String status, Map config) {
    def robotKey = config.robot ?: 'wxwork-robot'
    def emoji = getStatusEmoji(status)
    def color = getStatusColor(status)
    
    def content = """
## ${emoji} ${getDefaultTitle(status)}

${message}

> 构建号: #${BUILD_NUMBER}
> 触发者: ${getBuildUser()}
> 耗时: ${currentBuild.durationString}
> [查看详情](${BUILD_URL})
    """
    
    try {
        // 使用企业微信插件
        httpRequest(
            url: "https://qyapi.weixin.qq.com/cgi-bin/webhook/send?key=${robotKey}",
            httpMode: 'POST',
            contentType: 'APPLICATION_JSON',
            requestBody: """
{
    "msgtype": "markdown",
    "markdown": {
        "content": "${content.replace('"', '\\"').replace('\n', '\\n')}"
    }
}
            """
        )
    } catch (Exception e) {
        echo "Failed to send WxWork notification: ${e.message}"
    }
}

/**
 * 发送邮件通知
 */
def sendEmail(String title, String message, Map config) {
    def recipients = config.recipients ?: []
    
    def body = """
<!DOCTYPE html>
<html>
<head>
    <style>
        body { font-family: Arial, sans-serif; }
        .header { background: ${getStatusColor(currentBuild.result)}; color: white; padding: 20px; }
        .content { padding: 20px; }
        .info { background: #f5f5f5; padding: 10px; margin: 10px 0; }
        .footer { color: #666; font-size: 12px; padding: 20px; }
    </style>
</head>
<body>
    <div class="header">
        <h2>${title}</h2>
    </div>
    <div class="content">
        <p>${message}</p>
        <div class="info">
            <p><strong>项目:</strong> ${JOB_NAME}</p>
            <p><strong>构建号:</strong> #${BUILD_NUMBER}</p>
            <p><strong>触发者:</strong> ${getBuildUser()}</p>
            <p><strong>耗时:</strong> ${currentBuild.durationString}</p>
        </div>
        <p><a href="${BUILD_URL}">点击查看详情</a></p>
    </div>
    <div class="footer">
        <p>此邮件由 Jenkins 自动发送，请勿回复。</p>
    </div>
</body>
</html>
    """
    
    try {
        emailext(
            subject: title,
            body: body,
            mimeType: 'text/html',
            to: recipients.join(','),
            recipientProviders: config.recipientProviders ?: [developers(), requestor()]
        )
    } catch (Exception e) {
        echo "Failed to send email notification: ${e.message}"
    }
}

/**
 * 发送 Slack 通知
 */
def sendSlack(String message, String status, Map config) {
    def channel = config.slackChannel ?: '#jenkins'
    def color = getSlackColor(status)
    
    try {
        slackSend(
            channel: channel,
            color: color,
            message: """
*${JOB_NAME}* #${BUILD_NUMBER}
Status: *${status}*
${message}
<${BUILD_URL}|View Build>
            """
        )
    } catch (Exception e) {
        echo "Failed to send Slack notification: ${e.message}"
    }
}

/**
 * 获取默认标题
 */
def getDefaultTitle(String status) {
    def titles = [
        'SUCCESS': "构建成功: ${JOB_NAME}",
        'FAILURE': "构建失败: ${JOB_NAME}",
        'UNSTABLE': "构建不稳定: ${JOB_NAME}",
        'ABORTED': "构建取消: ${JOB_NAME}"
    ]
    return titles[status] ?: "构建完成: ${JOB_NAME}"
}

/**
 * 获取默认消息
 */
def getDefaultMessage(String status) {
    def branch = env.GIT_BRANCH ?: env.BRANCH_NAME ?: 'unknown'
    return "分支 **${branch}** 的构建已完成"
}

/**
 * 获取状态表情
 */
def getStatusEmoji(String status) {
    def emojis = [
        'SUCCESS': '✅',
        'FAILURE': '❌',
        'UNSTABLE': '⚠️',
        'ABORTED': '🚫'
    ]
    return emojis[status] ?: '📋'
}

/**
 * 获取状态颜色
 */
def getStatusColor(String status) {
    def colors = [
        'SUCCESS': '#36a64f',
        'FAILURE': '#dc3545',
        'UNSTABLE': '#ffc107',
        'ABORTED': '#6c757d'
    ]
    return colors[status] ?: '#17a2b8'
}

/**
 * 获取 Slack 颜色
 */
def getSlackColor(String status) {
    def colors = [
        'SUCCESS': 'good',
        'FAILURE': 'danger',
        'UNSTABLE': 'warning',
        'ABORTED': '#6c757d'
    ]
    return colors[status] ?: ''
}

/**
 * 获取构建触发者
 */
def getBuildUser() {
    def user = 'Jenkins'
    try {
        wrap([$class: 'BuildUser']) {
            user = env.BUILD_USER ?: 'Jenkins'
        }
    } catch (Exception e) {
        // 如果无法获取用户，尝试从环境变量获取
        user = env.GITLAB_USER_NAME ?: env.GIT_AUTHOR_NAME ?: 'Jenkins'
    }
    return user
}

/**
 * 构建成功通知
 */
def success(Map config = [:]) {
    config.status = 'SUCCESS'
    call(config)
}

/**
 * 构建失败通知
 */
def failure(Map config = [:]) {
    config.status = 'FAILURE'
    call(config)
}

/**
 * 部署通知
 */
def deploy(Map config = [:]) {
    def env = config.environment ?: 'production'
    def version = config.version ?: BUILD_NUMBER
    
    config.title = config.title ?: "部署完成: ${JOB_NAME}"
    config.message = config.message ?: """
部署环境: **${env}**
部署版本: **${version}**
    """
    
    call(config)
}

return this

