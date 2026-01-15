#Requires -RunAsAdministrator

param(
    [string]$JenkinsVersion = "2.426.3",
    [string]$JdkVersion = "17",
    [string]$InstallPath = "C:\Jenkins",
    [int]$HttpPort = 8080,
    [switch]$SkipJdk,
    [switch]$Silent
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    switch ($Level) {
        "INFO" { $color = "Cyan" }
        "SUCCESS" { $color = "Green" }
        "WARN" { $color = "Yellow" }
        "ERROR" { $color = "Red" }
        default { $color = "White" }
    }
    Write-Host "[$timestamp] [$Level] $Message" -ForegroundColor $color
}

function Test-Administrator {
    $currentUser = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($currentUser)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Refresh-EnvironmentPath {
    $machinePath = [System.Environment]::GetEnvironmentVariable("Path", [System.EnvironmentVariableTarget]::Machine)
    $userPath = [System.Environment]::GetEnvironmentVariable("Path", [System.EnvironmentVariableTarget]::User)
    $env:Path = $machinePath + ";" + $userPath
}

function Install-Chocolatey {
    Write-Log "Checking Chocolatey..."
    $chocoCmd = Get-Command choco -ErrorAction SilentlyContinue
    if ($null -eq $chocoCmd) {
        Write-Log "Installing Chocolatey..."
        Set-ExecutionPolicy Bypass -Scope Process -Force
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
        $url = "https://community.chocolatey.org/install.ps1"
        Invoke-Expression ((New-Object System.Net.WebClient).DownloadString($url))
        Refresh-EnvironmentPath
        Write-Log "Chocolatey installed" "SUCCESS"
    }
    else {
        Write-Log "Chocolatey already installed" "SUCCESS"
    }
}

function Install-JDK {
    param([string]$Version)
    Write-Log "Checking JDK $Version..."
    $javaHome = [System.Environment]::GetEnvironmentVariable("JAVA_HOME", [System.EnvironmentVariableTarget]::Machine)
    if ($javaHome -and (Test-Path (Join-Path $javaHome "bin\java.exe"))) {
        Write-Log "Java found at $javaHome" "SUCCESS"
        return
    }
    Write-Log "Installing OpenJDK $Version..."
    $pkg = "openjdk" + $Version
    & choco install $pkg -y
    Refresh-EnvironmentPath
    $env:JAVA_HOME = [System.Environment]::GetEnvironmentVariable("JAVA_HOME", [System.EnvironmentVariableTarget]::Machine)
    Write-Log "JDK $Version installed" "SUCCESS"
}

function Install-Git {
    Write-Log "Checking Git..."
    $gitCmd = Get-Command git -ErrorAction SilentlyContinue
    if ($null -eq $gitCmd) {
        Write-Log "Installing Git..."
        & choco install git -y
        Refresh-EnvironmentPath
        Write-Log "Git installed" "SUCCESS"
    }
    else {
        Write-Log "Git already installed" "SUCCESS"
    }
}

function Install-Jenkins {
    param([string]$Version, [string]$Path, [int]$Port)
    
    Write-Log "Installing Jenkins $Version..."
    
    if (-not (Test-Path $Path)) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
    }
    
    $jenkinsWar = Join-Path $Path "jenkins.war"
    $jenkinsUrl = "https://get.jenkins.io/war-stable/$Version/jenkins.war"
    
    if (-not (Test-Path $jenkinsWar)) {
        Write-Log "Downloading Jenkins WAR..."
        try {
            Invoke-WebRequest -Uri $jenkinsUrl -OutFile $jenkinsWar -UseBasicParsing
        }
        catch {
            Write-Log "Primary download failed, trying mirror..." "WARN"
            $mirror = "https://mirrors.tuna.tsinghua.edu.cn/jenkins/war-stable/$Version/jenkins.war"
            Invoke-WebRequest -Uri $mirror -OutFile $jenkinsWar -UseBasicParsing
        }
        Write-Log "Jenkins WAR downloaded" "SUCCESS"
    }
    
    $jenkinsHome = Join-Path $Path "jenkins_home"
    if (-not (Test-Path $jenkinsHome)) {
        New-Item -ItemType Directory -Path $jenkinsHome -Force | Out-Null
    }
    [System.Environment]::SetEnvironmentVariable("JENKINS_HOME", $jenkinsHome, [System.EnvironmentVariableTarget]::Machine)
    $env:JENKINS_HOME = $jenkinsHome
    
    Write-Log "Creating startup script..."
    $batchFile = Join-Path $Path "start-jenkins.bat"
    $line1 = "@echo off"
    $line2 = "set JENKINS_HOME=" + $jenkinsHome
    $line3 = "set JAVA_HOME=%JAVA_HOME%"
    $line4 = "echo Starting Jenkins..."
    $line5 = '"%JAVA_HOME%\bin\java.exe" -Xmx1024m -jar "' + $jenkinsWar + '" --httpPort=' + $Port
    $line6 = "pause"
    $batchLines = @($line1, $line2, $line3, $line4, $line5, $line6)
    $batchLines | Out-File -FilePath $batchFile -Encoding ASCII
    
    $nssmCmd = Get-Command nssm -ErrorAction SilentlyContinue
    if ($nssmCmd) {
        Write-Log "Creating Windows service with NSSM..."
        $javaPath = Join-Path $env:JAVA_HOME "bin\java.exe"
        $args = "-Xmx1024m -jar `"$jenkinsWar`" --httpPort=$Port"
        & nssm install Jenkins $javaPath $args
        & nssm set Jenkins AppDirectory $Path
        & nssm set Jenkins AppEnvironmentExtra "JENKINS_HOME=$jenkinsHome"
        & nssm set Jenkins Description "Jenkins CI/CD Server"
        & nssm set Jenkins Start SERVICE_AUTO_START
        Write-Log "Jenkins service created" "SUCCESS"
    }
    else {
        Write-Log "Tip: Install NSSM to run Jenkins as Windows service" "WARN"
        Write-Log "Run: choco install nssm -y" "WARN"
    }
    
    Write-Log "Jenkins installed" "SUCCESS"
}

function New-JenkinsFirewallRule {
    param([int]$Port)
    Write-Log "Configuring firewall..."
    $ruleName = "Jenkins (Port $Port)"
    $existing = Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue
    if ($existing) {
        Remove-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue
    }
    New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -Protocol TCP -LocalPort $Port -Action Allow -Profile Any | Out-Null
    Write-Log "Firewall configured" "SUCCESS"
}

function Start-JenkinsServer {
    param([string]$Path, [int]$Port)
    
    Write-Log "Starting Jenkins..."
    
    $jenkinsWar = Join-Path $Path "jenkins.war"
    $jenkinsHome = Join-Path $Path "jenkins_home"
    
    if (-not $env:JAVA_HOME) {
        $env:JAVA_HOME = [System.Environment]::GetEnvironmentVariable("JAVA_HOME", [System.EnvironmentVariableTarget]::Machine)
    }
    
    if (-not $env:JAVA_HOME) {
        Write-Log "Error: JAVA_HOME not set" "ERROR"
        return
    }
    
    $javaExe = Join-Path $env:JAVA_HOME "bin\java.exe"
    if (-not (Test-Path $javaExe)) {
        Write-Log "Error: Java not found at $javaExe" "ERROR"
        return
    }
    
    $env:JENKINS_HOME = $jenkinsHome
    
    $pinfo = New-Object System.Diagnostics.ProcessStartInfo
    $pinfo.FileName = $javaExe
    $pinfo.Arguments = "-Xmx1024m -jar `"$jenkinsWar`" --httpPort=$Port"
    $pinfo.WorkingDirectory = $Path
    $pinfo.UseShellExecute = $true
    $pinfo.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Minimized
    
    $process = [System.Diagnostics.Process]::Start($pinfo)
    Write-Log "Jenkins started (PID: $($process.Id))" "SUCCESS"
    
    Write-Log "Waiting for Jenkins to initialize..."
    $maxWait = 120
    $waited = 0
    while ($waited -lt $maxWait) {
        Start-Sleep -Seconds 5
        $waited = $waited + 5
        try {
            $uri = "http://localhost:$Port"
            $response = Invoke-WebRequest -Uri $uri -UseBasicParsing -TimeoutSec 5 -ErrorAction SilentlyContinue
            if ($response.StatusCode -eq 200 -or $response.StatusCode -eq 403) {
                break
            }
        }
        catch {
            Write-Host "." -NoNewline
        }
    }
    Write-Host ""
    
    $secretFile = Join-Path $jenkinsHome "secrets\initialAdminPassword"
    if (Test-Path $secretFile) {
        $initialPassword = (Get-Content $secretFile -Raw).Trim()
        Write-Log "========================================" "SUCCESS"
        Write-Log "Jenkins installed successfully!" "SUCCESS"
        Write-Log "========================================" "SUCCESS"
        Write-Log "URL: http://localhost:$Port" "INFO"
        Write-Log "Initial Admin Password: $initialPassword" "WARN"
        Write-Log "========================================" "SUCCESS"
    }
    else {
        Write-Log "Jenkins is starting, please visit http://localhost:$Port" "INFO"
    }
}

function Show-PostInstallInfo {
    param([string]$Path, [int]$Port)
    Write-Log ""
    Write-Log "==================== Installation Info ====================" "SUCCESS"
    Write-Log "Jenkins Path: $Path" "INFO"
    Write-Log "Jenkins Home: $Path\jenkins_home" "INFO"
    Write-Log "URL: http://localhost:$Port" "INFO"
    Write-Log "============================================================" "SUCCESS"
    Write-Log ""
    Write-Log "Next Steps:" "INFO"
    Write-Log "1. Visit Jenkins console to complete setup wizard" "INFO"
    Write-Log "2. Install suggested plugins" "INFO"
    Write-Log "3. Create admin account" "INFO"
    Write-Log "4. Configure system settings" "INFO"
    Write-Log ""
    Write-Log "Startup script: $Path\start-jenkins.bat" "INFO"
    Write-Log ""
}

Write-Log "========================================" "INFO"
Write-Log "   Jenkins Windows Installation Script" "INFO"
Write-Log "========================================" "INFO"

if (-not (Test-Administrator)) {
    Write-Log "Please run this script as Administrator!" "ERROR"
    exit 1
}

try {
    Install-Chocolatey
    
    if (-not $SkipJdk) {
        Install-JDK -Version $JdkVersion
    }
    
    Install-Git
    
    Install-Jenkins -Version $JenkinsVersion -Path $InstallPath -Port $HttpPort
    
    New-JenkinsFirewallRule -Port $HttpPort
    
    Show-PostInstallInfo -Path $InstallPath -Port $HttpPort
    
    if (-not $Silent) {
        $startNow = Read-Host "Start Jenkins now? (Y/n)"
        if ($startNow -ne "n" -and $startNow -ne "N") {
            Start-JenkinsServer -Path $InstallPath -Port $HttpPort
        }
    }
}
catch {
    Write-Log "Installation failed: $($_.Exception.Message)" "ERROR"
    exit 1
}

Write-Log "Installation script completed" "SUCCESS"
