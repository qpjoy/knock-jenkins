#!/bin/bash
#
# Jenkins 安装脚本 - CentOS/RHEL/Rocky/Alma
# 支持 CentOS 7+, RHEL 7+, Rocky 8+, Alma 8+
#
# 使用方法:
#   sudo bash install-jenkins-rhel.sh [选项]
#
# 选项:
#   --port PORT       HTTP 端口 (默认: 8080)
#   --memory SIZE     JVM 内存 (默认: 1024m)
#   --skip-java       跳过 Java 安装
#   --help            显示帮助

set -euo pipefail

# ==================== 配置 ====================
JENKINS_PORT=8080
JENKINS_MEMORY="1024m"
JAVA_VERSION="17"
SKIP_JAVA=false

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

# ==================== 函数 ====================

log() {
    local level=$1
    shift
    local message=$*
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    
    case $level in
        INFO)    echo -e "${CYAN}[$timestamp] [INFO] $message${NC}" ;;
        SUCCESS) echo -e "${GREEN}[$timestamp] [SUCCESS] $message${NC}" ;;
        WARN)    echo -e "${YELLOW}[$timestamp] [WARN] $message${NC}" ;;
        ERROR)   echo -e "${RED}[$timestamp] [ERROR] $message${NC}" ;;
    esac
}

show_help() {
    cat << EOF
Jenkins 安装脚本 - CentOS/RHEL

使用方法:
    sudo bash install-jenkins-rhel.sh [选项]

选项:
    --port PORT       HTTP 端口 (默认: 8080)
    --memory SIZE     JVM 内存 (默认: 1024m)
    --skip-java       跳过 Java 安装
    --help            显示帮助

示例:
    sudo bash install-jenkins-rhel.sh
    sudo bash install-jenkins-rhel.sh --port 9090 --memory 2048m
EOF
}

check_root() {
    if [[ $EUID -ne 0 ]]; then
        log ERROR "请使用 root 权限运行此脚本: sudo bash $0"
        exit 1
    fi
}

check_os() {
    if [[ ! -f /etc/redhat-release ]]; then
        log ERROR "此脚本仅支持 CentOS/RHEL/Rocky/Alma 系统"
        log INFO "Debian/Ubuntu 请使用 install-jenkins-debian.sh"
        exit 1
    fi
    
    source /etc/os-release
    log INFO "检测到系统: $PRETTY_NAME"
}

update_system() {
    log INFO "更新系统软件包..."
    
    # 检测包管理器
    if command -v dnf &> /dev/null; then
        PKG_MANAGER="dnf"
    else
        PKG_MANAGER="yum"
    fi
    
    $PKG_MANAGER update -y -q
    $PKG_MANAGER install -y -q curl wget
    
    log SUCCESS "系统更新完成"
}

install_java() {
    if [[ "$SKIP_JAVA" == "true" ]]; then
        log WARN "跳过 Java 安装"
        return
    fi
    
    log INFO "安装 OpenJDK $JAVA_VERSION..."
    
    # 检查是否已安装
    if command -v java &> /dev/null; then
        java_version=$(java -version 2>&1 | head -n 1)
        log INFO "检测到 Java: $java_version"
        
        read -p "是否重新安装 Java? (y/N): " reinstall
        if [[ "$reinstall" != "y" && "$reinstall" != "Y" ]]; then
            log INFO "保留现有 Java 安装"
            return
        fi
    fi
    
    $PKG_MANAGER install -y java-${JAVA_VERSION}-openjdk java-${JAVA_VERSION}-openjdk-devel
    
    # 设置 JAVA_HOME
    JAVA_HOME=$(dirname $(dirname $(readlink -f $(which java))))
    echo "export JAVA_HOME=$JAVA_HOME" >> /etc/profile.d/java.sh
    source /etc/profile.d/java.sh
    
    log SUCCESS "OpenJDK $JAVA_VERSION 安装完成"
    java -version
}

install_git() {
    log INFO "安装 Git..."
    
    if command -v git &> /dev/null; then
        log INFO "Git 已安装: $(git --version)"
        return
    fi
    
    $PKG_MANAGER install -y git
    log SUCCESS "Git 安装完成"
}

add_jenkins_repo() {
    log INFO "添加 Jenkins 官方仓库..."
    
    # 添加 Jenkins GPG 密钥
    rpm --import https://pkg.jenkins.io/redhat-stable/jenkins.io-2023.key
    
    # 添加仓库
    cat > /etc/yum.repos.d/jenkins.repo << 'EOF'
[jenkins]
name=Jenkins-stable
baseurl=https://pkg.jenkins.io/redhat-stable/
gpgcheck=1
gpgkey=https://pkg.jenkins.io/redhat-stable/jenkins.io-2023.key
enabled=1
EOF
    
    log SUCCESS "Jenkins 仓库添加完成"
}

install_jenkins() {
    log INFO "安装 Jenkins..."
    
    $PKG_MANAGER install -y jenkins
    
    log SUCCESS "Jenkins 安装完成"
}

configure_jenkins() {
    log INFO "配置 Jenkins..."
    
    # 修改 Jenkins 配置
    if [[ -f /etc/sysconfig/jenkins ]]; then
        # CentOS 7 / RHEL 7
        sed -i "s/JENKINS_PORT=.*/JENKINS_PORT=\"${JENKINS_PORT}\"/" /etc/sysconfig/jenkins
        sed -i "s/JENKINS_JAVA_OPTIONS=.*/JENKINS_JAVA_OPTIONS=\"-Djava.awt.headless=true -Xmx${JENKINS_MEMORY}\"/" /etc/sysconfig/jenkins
    fi
    
    # 配置 systemd
    mkdir -p /etc/systemd/system/jenkins.service.d
    cat > /etc/systemd/system/jenkins.service.d/override.conf << EOF
[Service]
Environment="JENKINS_PORT=${JENKINS_PORT}"
Environment="JAVA_OPTS=-Xmx${JENKINS_MEMORY} -Djava.awt.headless=true"
EOF

    systemctl daemon-reload
    log SUCCESS "Jenkins 配置完成"
}

configure_firewall() {
    log INFO "配置防火墙..."
    
    if command -v firewall-cmd &> /dev/null; then
        firewall-cmd --permanent --add-port=${JENKINS_PORT}/tcp
        firewall-cmd --reload
        log SUCCESS "firewalld 防火墙规则已添加"
    else
        log WARN "未检测到 firewalld，请手动配置端口 ${JENKINS_PORT}"
    fi
}

configure_selinux() {
    log INFO "配置 SELinux..."
    
    if command -v getenforce &> /dev/null; then
        selinux_status=$(getenforce)
        
        if [[ "$selinux_status" == "Enforcing" ]]; then
            # 允许 Jenkins 端口
            if command -v semanage &> /dev/null; then
                semanage port -a -t http_port_t -p tcp ${JENKINS_PORT} 2>/dev/null || true
            fi
            log SUCCESS "SELinux 配置完成"
        else
            log INFO "SELinux 状态: $selinux_status"
        fi
    fi
}

start_jenkins() {
    log INFO "启动 Jenkins 服务..."
    
    systemctl enable jenkins
    systemctl start jenkins
    
    # 等待 Jenkins 启动
    log INFO "等待 Jenkins 初始化..."
    sleep 10
    
    for i in {1..30}; do
        if systemctl is-active --quiet jenkins; then
            break
        fi
        sleep 2
        echo -n "."
    done
    echo ""
    
    if systemctl is-active --quiet jenkins; then
        log SUCCESS "Jenkins 服务已启动"
    else
        log ERROR "Jenkins 启动失败，请检查日志"
        journalctl -u jenkins -n 50
        exit 1
    fi
}

show_info() {
    local ip_addr=$(hostname -I | awk '{print $1}')
    local initial_password=""
    
    # 等待密码文件生成
    for i in {1..30}; do
        if [[ -f /var/lib/jenkins/secrets/initialAdminPassword ]]; then
            initial_password=$(cat /var/lib/jenkins/secrets/initialAdminPassword)
            break
        fi
        sleep 2
    done
    
    echo ""
    log SUCCESS "=========================================="
    log SUCCESS "   Jenkins 安装完成！"
    log SUCCESS "=========================================="
    echo ""
    log INFO "访问地址:"
    log INFO "  - 本地: http://localhost:${JENKINS_PORT}"
    log INFO "  - 远程: http://${ip_addr}:${JENKINS_PORT}"
    echo ""
    if [[ -n "$initial_password" ]]; then
        log WARN "初始管理员密码: $initial_password"
    else
        log WARN "获取初始密码: sudo cat /var/lib/jenkins/secrets/initialAdminPassword"
    fi
    echo ""
    log INFO "常用命令:"
    log INFO "  - 查看状态: sudo systemctl status jenkins"
    log INFO "  - 重启服务: sudo systemctl restart jenkins"
    log INFO "  - 查看日志: sudo journalctl -u jenkins -f"
    log SUCCESS "=========================================="
}

# ==================== 参数解析 ====================

while [[ $# -gt 0 ]]; do
    case $1 in
        --port)
            JENKINS_PORT="$2"
            shift 2
            ;;
        --memory)
            JENKINS_MEMORY="$2"
            shift 2
            ;;
        --skip-java)
            SKIP_JAVA=true
            shift
            ;;
        --help)
            show_help
            exit 0
            ;;
        *)
            log ERROR "未知参数: $1"
            show_help
            exit 1
            ;;
    esac
done

# ==================== 主程序 ====================

log INFO "=========================================="
log INFO "   Jenkins 安装脚本 - CentOS/RHEL"
log INFO "=========================================="
log INFO "端口: ${JENKINS_PORT}"
log INFO "内存: ${JENKINS_MEMORY}"
log INFO "=========================================="

check_root
check_os
update_system
install_java
install_git
add_jenkins_repo
install_jenkins
configure_jenkins
configure_firewall
configure_selinux
start_jenkins
show_info

