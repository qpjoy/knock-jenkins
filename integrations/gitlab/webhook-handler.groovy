/**
 * GitLab Webhook 处理器
 * 
 * 用于解析 GitLab Webhook 事件并执行相应操作
 * 可以在共享库中使用
 */

import groovy.json.JsonSlurper

/**
 * 解析 GitLab Webhook 事件
 */
def parseWebhookEvent(String payload) {
    def json = new JsonSlurper().parseText(payload)
    
    def event = [:]
    event.eventType = json.object_kind ?: json.event_name
    
    switch (event.eventType) {
        case 'push':
            event.branch = json.ref?.replaceFirst('refs/heads/', '')
            event.beforeSha = json.before
            event.afterSha = json.after
            event.commits = json.commits
            event.totalCommits = json.total_commits_count
            event.user = json.user_name
            event.projectName = json.project?.name
            event.projectUrl = json.project?.web_url
            break
            
        case 'merge_request':
            event.action = json.object_attributes?.action
            event.mrId = json.object_attributes?.iid
            event.mrTitle = json.object_attributes?.title
            event.mrDescription = json.object_attributes?.description
            event.sourceBranch = json.object_attributes?.source_branch
            event.targetBranch = json.object_attributes?.target_branch
            event.state = json.object_attributes?.state
            event.user = json.user?.username
            event.projectName = json.project?.name
            event.projectUrl = json.project?.web_url
            break
            
        case 'tag_push':
            event.tag = json.ref?.replaceFirst('refs/tags/', '')
            event.sha = json.after
            event.user = json.user_name
            event.projectName = json.project?.name
            break
            
        case 'note':
            event.noteType = json.object_attributes?.noteable_type
            event.note = json.object_attributes?.note
            event.user = json.user?.username
            if (json.merge_request) {
                event.mrId = json.merge_request?.iid
                event.sourceBranch = json.merge_request?.source_branch
                event.targetBranch = json.merge_request?.target_branch
            }
            break
            
        default:
            echo "Unknown event type: ${event.eventType}"
    }
    
    return event
}

/**
 * 判断是否应该触发构建
 */
def shouldBuild(Map event, Map config = [:]) {
    def allowedBranches = config.branches ?: ['main', 'develop', 'feature/*', 'bugfix/*', 'hotfix/*']
    def skipKeywords = config.skipKeywords ?: ['[skip ci]', '[ci skip]', '[no ci]']
    
    // 检查事件类型
    switch (event.eventType) {
        case 'push':
            // 检查分支
            if (!matchBranch(event.branch, allowedBranches)) {
                echo "Branch ${event.branch} not in allowed branches"
                return false
            }
            
            // 检查提交信息中的跳过关键字
            if (event.commits?.any { commit ->
                skipKeywords.any { keyword -> commit.message?.contains(keyword) }
            }) {
                echo "Found skip keyword in commit message"
                return false
            }
            
            // 空提交检查
            if (event.beforeSha == event.afterSha) {
                echo "No changes detected"
                return false
            }
            
            return true
            
        case 'merge_request':
            // 只在特定动作时触发
            def triggerActions = config.mrActions ?: ['open', 'reopen', 'update']
            if (!triggerActions.contains(event.action)) {
                echo "MR action ${event.action} not in trigger actions"
                return false
            }
            return true
            
        case 'tag_push':
            return config.buildOnTag ?: false
            
        case 'note':
            // 检查评论中的触发关键字
            def triggerKeywords = config.noteKeywords ?: ['Jenkins please retry', 'rebuild']
            return triggerKeywords.any { keyword -> event.note?.contains(keyword) }
            
        default:
            return false
    }
}

/**
 * 分支匹配
 */
def matchBranch(String branch, List<String> patterns) {
    return patterns.any { pattern ->
        if (pattern.contains('*')) {
            def regex = pattern.replace('*', '.*')
            branch ==~ regex
        } else {
            branch == pattern
        }
    }
}

/**
 * 设置构建描述
 */
def setBuildDescription(Map event) {
    def description = ""
    
    switch (event.eventType) {
        case 'push':
            description = "Push to ${event.branch} by ${event.user} (${event.totalCommits} commits)"
            break
        case 'merge_request':
            description = "MR !${event.mrId}: ${event.mrTitle} (${event.sourceBranch} → ${event.targetBranch})"
            break
        case 'tag_push':
            description = "Tag ${event.tag} by ${event.user}"
            break
        default:
            description = "${event.eventType} by ${event.user}"
    }
    
    currentBuild.description = description
}

/**
 * 获取检出配置
 */
def getCheckoutConfig(Map event) {
    def config = [:]
    
    switch (event.eventType) {
        case 'push':
            config.branch = event.branch
            config.sha = event.afterSha
            break
        case 'merge_request':
            // 对于 MR，检出合并后的结果
            config.branch = event.sourceBranch
            config.mergeTarget = event.targetBranch
            break
        case 'tag_push':
            config.tag = event.tag
            config.sha = event.sha
            break
    }
    
    return config
}

/**
 * 发送 GitLab 通知
 */
def notifyGitLab(Map event, String status, String message = null) {
    // 更新提交状态
    if (event.afterSha || event.sha) {
        updateGitlabCommitStatus name: 'jenkins', state: status
    }
    
    // MR 评论
    if (event.eventType == 'merge_request' && message) {
        addGitLabMRComment(comment: message)
    }
}

return this

