解决方案：先跳过插件安装，进入 Jenkins 后再配置国内镜像源
步骤 1：点击右上角的 "×" 关闭插件选择窗口
或者点击 "无"（None）取消所有插件选择，然后点击 "安装"
步骤 2：跳过创建用户（可选）
点击 "使用admin账户继续" 或创建新用户
步骤 3：完成设置
确认 Jenkins URL，点击完成

进入 Jenkins 后，配置国内镜像源：
1. 进入 Manage Jenkins → Plugins → Advanced settings
2. 找到 Update Site，将 URL 改为清华镜像：
    https://mirrors.tuna.tsinghua.edu.cn/jenkins/updates/update-center.json
3. 点击 Submit，然后点击 Check now
4. 回到 Available plugins，搜索并安装需要的插件：
- Git
- Pipeline
- Credentials Binding
- GitLab Plugin（之后集成用）

或者，直接在容器内修改更新源：
```bash
# 进入容器
docker exec -it -u root jenkins bash

# 修改更新源
cd /var/jenkins_home/
mkdir -p updates
echo '{"connectionCheckUrl":"https://www.baidu.com"}' > updates/default.json

# 退出容器
exit

# 重启 Jenkins
docker restart jenkins
```