#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Jenkins Windows 卸载脚本
.DESCRIPTION
    完整卸载 Jenkins 及相关配置
.NOTES
    需要以管理员权限运行
#>

param(
    [string]$InstallPath = "C:\Jenkins",
    [switch]$KeepData,
    [switch]$Force
)

$ErrorActionPreference = "Stop"

function Write-Log {
    param(
        [string]$Message,
        [string]$Level = "INFO"
    )
    
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    
    switch ($Level) {
        "INFO"    { $color = "Cyan" }
        "SUCCESS" { $color = "Green" }
        "WARN"    { $color = "Yellow" }
        "ERROR"   { $color = "Red" }
        default   { $color = "White" }
    }
    
    Write-Host "[$timestamp] [$Level] $Message" -ForegroundColor $color
}

Write-Log "========================================" "INFO"
Write-Log "   Jenkins Windows 卸载脚本" "INFO"
Write-Log "========================================" "INFO"

# 确认卸载
if (-not $Force) {
    $confirm = Read-Host "确定要卸载 Jenkins 吗? (y/N)"
    if ($confirm -ne "y" -and $confirm -ne "Y") {
        Write-Log "取消卸载" "WARN"
        exit 0
    }
}

try {
    # 停止 Jenkins 服务
    Write-Log "停止 Jenkins 服务..."
    
    $service = Get-Service -Name "Jenkins" -ErrorAction SilentlyContinue
    if ($service) {
        Stop-Service -Name "Jenkins" -Force -ErrorAction SilentlyContinue
        
        # 删除服务
        $nssmCmd = Get-Command nssm -ErrorAction SilentlyContinue
        if ($nssmCmd) {
            & nssm remove Jenkins confirm
        }
        else {
            & sc.exe delete Jenkins
        }
        Write-Log "Jenkins 服务已删除" "SUCCESS"
    }
    else {
        Write-Log "未找到 Jenkins 服务" "INFO"
    }
    
    # 停止 Jenkins Java 进程
    Write-Log "停止 Jenkins 进程..."
    $javaProcesses = Get-Process -Name "java" -ErrorAction SilentlyContinue
    foreach ($proc in $javaProcesses) {
        try {
            $cmdLine = (Get-CimInstance Win32_Process -Filter "ProcessId = $($proc.Id)").CommandLine
            if ($cmdLine -and $cmdLine -like "*jenkins*") {
                Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
                Write-Log "已停止 Jenkins 进程 (PID: $($proc.Id))" "SUCCESS"
            }
        }
        catch {
            # 忽略错误
        }
    }
    
    # 删除防火墙规则
    Write-Log "删除防火墙规则..."
    $rules = Get-NetFirewallRule -DisplayName "Jenkins*" -ErrorAction SilentlyContinue
    foreach ($rule in $rules) {
        Remove-NetFirewallRule -Name $rule.Name -ErrorAction SilentlyContinue
    }
    Write-Log "防火墙规则已清理" "SUCCESS"
    
    # 删除环境变量
    Write-Log "清理环境变量..."
    [System.Environment]::SetEnvironmentVariable("JENKINS_HOME", $null, [System.EnvironmentVariableTarget]::Machine)
    Write-Log "环境变量已清理" "SUCCESS"
    
    # 删除安装目录
    if (-not $KeepData) {
        Write-Log "删除安装目录: $InstallPath"
        if (Test-Path $InstallPath) {
            Remove-Item -Path $InstallPath -Recurse -Force
            Write-Log "安装目录已删除" "SUCCESS"
        }
        else {
            Write-Log "安装目录不存在" "INFO"
        }
    }
    else {
        Write-Log "保留数据目录: $InstallPath\jenkins_home" "WARN"
        # 只删除 WAR 文件和启动脚本
        $warFile = Join-Path $InstallPath "jenkins.war"
        $batFile = Join-Path $InstallPath "start-jenkins.bat"
        
        if (Test-Path $warFile) {
            Remove-Item -Path $warFile -Force -ErrorAction SilentlyContinue
        }
        if (Test-Path $batFile) {
            Remove-Item -Path $batFile -Force -ErrorAction SilentlyContinue
        }
        Write-Log "程序文件已删除，数据已保留" "SUCCESS"
    }
    
    Write-Log "========================================" "SUCCESS"
    Write-Log "Jenkins 卸载完成！" "SUCCESS"
    Write-Log "========================================" "SUCCESS"
}
catch {
    Write-Log "卸载过程中出错: $($_.Exception.Message)" "ERROR"
    exit 1
}
