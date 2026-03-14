# speak_stop.ps1 - Stop TTS Service
$pidFile = "$env:TEMP\vscode_speech_service.pid"

if (Test-Path $pidFile) {
    $servicePid = (Get-Content $pidFile -Raw).Trim()
    Stop-Process -Id $servicePid -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 200
    Remove-Item $pidFile -Force
    Write-Host "Service stopped."
} else {
    Write-Host "No active service found."
}