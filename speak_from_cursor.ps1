param([string]$filePath, [int]$lineNumber=1)

$scriptDir = Split-Path $MyInvocation.MyCommand.Path
$serviceScript = Join-Path $scriptDir "speak_service.ps1"
$pidFile = "$env:TEMP\vscode_speech_service.pid"

# 如果存在旧进程，终止它
if (Test-Path $pidFile) {
    $oldPid = (Get-Content $pidFile -Raw).Trim()
    Stop-Process -Id $oldPid -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 300
}

# 以隐藏窗口启动服务脚本
Start-Process powershell -ArgumentList @(
    "-NoProfile",
    "-ExecutionPolicy", "Bypass",
    "-File", "`"$serviceScript`"",
    "start",
    "`"$filePath`"",
    $lineNumber
) -WindowStyle Hidden