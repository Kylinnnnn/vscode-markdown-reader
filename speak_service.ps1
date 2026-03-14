param([string]$command, [string]$filePath, [int]$startLine=1)

# 日志文件（与脚本同一目录）
$logFile = Join-Path $PSScriptRoot "speech_service_log.txt"
function Write-Log { param([string]$msg) "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss'): $msg" | Out-File $logFile -Append }

Write-Log "=== 服务启动 ==="
Write-Log "Command: $command, File: $filePath, StartLine: $startLine"

$pidFile = "$env:TEMP\vscode_speech_service.pid"
function Write-PidToFile { $PID | Out-File $pidFile -Encoding UTF8 -Force }
function Remove-PidFile { if (Test-Path $pidFile) { Remove-Item $pidFile -Force -ErrorAction SilentlyContinue } }

try {
    switch ($command.ToLower()) {
        "start" {
            # ---------- Markdown 清理函数 ----------
            function Remove-Markdown {
                param([string]$text)
                # 移除内联标记（保留行首结构标记）
                $text = [regex]::Replace($text, '`([^`]*)`', '$1')
                $text = [regex]::Replace($text, '!\[([^\]]*)\]\([^\)]*\)', '$1')
                $text = [regex]::Replace($text, '\[([^\]]*)\]\([^\)]*\)', '$1')
                $text = [regex]::Replace($text, '\*\*([^*]+)\*\*', '$1')
                $text = [regex]::Replace($text, '\*([^*]+)\*', '$1')
                $text = [regex]::Replace($text, '__([^_]+)__', '$1')
                $text = [regex]::Replace($text, '_([^_]+)_', '$1')
                $text = [regex]::Replace($text, '\|', ' ')
                $text = [regex]::Replace($text, '(\r?\n){3,}', "`r`n`r`n")
                return $text.Trim()
            }

            # ---------- 停顿构建函数 ----------
            function ConvertTo-PromptWithBreaks {
                param([string]$text)
                $builder = New-Object System.Speech.Synthesis.PromptBuilder
                $lines = $text -split "`r?`n"
                $i = 0
                $inCodeBlock = $false
                while ($i -lt $lines.Count) {
                    $rawLine = $lines[$i]
                    $line = $rawLine.TrimEnd()
                    # 代码块标记
                    if ($line -match '^```') {
                        if (!$inCodeBlock) {
                            $builder.AppendBreak([System.Speech.Synthesis.PromptBreak]::ExtraLarge)
                            $inCodeBlock = $true
                        } else {
                            $builder.AppendBreak([System.Speech.Synthesis.PromptBreak]::ExtraLarge)
                            $inCodeBlock = $false
                        }
                        $i++
                        continue
                    }
                    if ($inCodeBlock) {
                        if (![string]::IsNullOrWhiteSpace($line)) {
                            $builder.AppendText($line)
                        }
                        $builder.AppendBreak([System.Speech.Synthesis.PromptBreak]::Small)
                        $i++
                        continue
                    }
                    # 标题
                    if ($line -match '^(#{1,6})\s+(.*)') {
                        $headerText = $matches[2].Trim()
                        if ($i -gt 0) { $builder.AppendBreak([System.Speech.Synthesis.PromptBreak]::ExtraLarge) }
                        $builder.AppendText($headerText)
                        $builder.AppendBreak([System.Speech.Synthesis.PromptBreak]::ExtraLarge)
                        $i++
                        continue
                    }
                    # 列表项（无序）
                    if ($line -match '^[\*\-\+]\s+(.*)') {
                        $itemText = $matches[1].Trim()
                        $builder.AppendText($itemText)
                        if ($i -lt $lines.Count-1 -and ($lines[$i+1] -match '^[\*\-\+]|\d+\.')) {
                            $builder.AppendBreak([System.Speech.Synthesis.PromptBreak]::Medium)
                        }
                        $i++
                        continue
                    }
                    # 列表项（有序）
                    if ($line -match '^(\d+)\.\s+(.*)') {
                        $itemText = $matches[2].Trim()
                        $builder.AppendText($itemText)
                        if ($i -lt $lines.Count-1 -and ($lines[$i+1] -match '^[\*\-\+]|\d+\.')) {
                            $builder.AppendBreak([System.Speech.Synthesis.PromptBreak]::Medium)
                        }
                        $i++
                        continue
                    }
                    # 引用
                    if ($line -match '^>\s+(.*)') {
                        $quoteText = $matches[1].Trim()
                        $builder.AppendText($quoteText)
                        $i++
                        continue
                    }
                    # 分隔线
                    if ($line -match '^[\*\-_]{3,}$') {
                        $builder.AppendBreak([System.Speech.Synthesis.PromptBreak]::ExtraLarge)
                        $i++
                        continue
                    }
                    # 普通文本：按句子拆分
                    if (![string]::IsNullOrWhiteSpace($line)) {
                        if ($i -gt 0 -and [string]::IsNullOrWhiteSpace($lines[$i-1])) {
                            $builder.AppendBreak([System.Speech.Synthesis.PromptBreak]::Large)
                        }
                        $sentences = $line -split '(?<=[。？！\.\!\?])\s+(?![^\(\)]*\))'
                        for ($j = 0; $j -lt $sentences.Count; $j++) {
                            $sentence = $sentences[$j].Trim()
                            if ($sentence -ne '') {
                                $builder.AppendText($sentence)
                                if ($j -lt $sentences.Count - 1) {
                                    $builder.AppendBreak([System.Speech.Synthesis.PromptBreak]::Small)
                                }
                            }
                        }
                    }
                    $i++
                }
                return $builder
            }

            # ---------- 终止旧进程 ----------
            $oldPid = if (Test-Path $pidFile) { (Get-Content $pidFile -Raw).Trim() }
            if ($oldPid) {
                Write-Log "Terminating old process PID: $oldPid"
                Stop-Process -Id $oldPid -Force -ErrorAction SilentlyContinue
                Start-Sleep -Milliseconds 200
            }

            # 写入当前 PID
            Write-PidToFile
            Write-Log "Current process PID: $PID"

            # 读取文件
            if (-not (Test-Path $filePath)) {
                throw "File does not exist: $filePath"
            }
            $content = Get-Content -Path $filePath -Encoding UTF8 -Raw
            Write-Log "File read successfully, raw length: $($content.Length)"

            # 行截取
            if ($startLine -gt 1) {
                $lines = $content -split "`r?`n"
                if ($startLine -le $lines.Count) {
                    $content = $lines[($startLine-1)..($lines.Count-1)] -join "`r`n"
                    Write-Log "After line truncation length: $($content.Length)"
                }
            }

            # Markdown 清理（仅 .md 文件）
            if ([System.IO.Path]::GetExtension($filePath) -eq '.md') {
                $content = Remove-Markdown -text $content
                Write-Log "After Markdown cleaning length: $($content.Length)"
            }

            if ([string]::IsNullOrWhiteSpace($content)) {
                throw "朗读内容为空！"
            }

            # 语音合成
            Add-Type -AssemblyName System.Speech
            $speaker = New-Object System.Speech.Synthesis.SpeechSynthesizer
            
            # 构建停顿
            $prompt = ConvertTo-PromptWithBreaks -text $content
            Write-Log "PromptBuilder built successfully"

            # 检查语音
            $voices = $speaker.GetInstalledVoices()
            Write-Log "Number of installed voices: $($voices.Count)"
            if ($voices.Count -eq 0) {
                throw "No voice installed!"
            }
            # 可选：选择中文语音
            $chineseVoice = $voices | Where-Object { $_.VoiceInfo.Culture.Name -eq 'zh-CN' -or $_.VoiceInfo.Name -like '*Chinese*' } | Select-Object -First 1
            if ($chineseVoice) {
                $speaker.SelectVoice($chineseVoice.VoiceInfo.Name)
                Write-Log "Selected voice: $($chineseVoice.VoiceInfo.Name)"
            }

            # 开始朗读（同步）
            Write-Log "Starting speech..."
            $speaker.Speak($prompt)
            Write-Log "Speech finished"

            $speaker.Dispose()
            Write-Log "Resources released"
        }
    }
}
catch {
    Write-Log "ERROR: $_"
    Write-Host "An error occurred, please check log: $logFile"
}
finally {
    Remove-PidFile
    Write-Log "=== Service ended ==="
}