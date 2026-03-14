# VSCode Markdown 朗读助手

这是一个为 VS Code 或其他编辑器设计的 PowerShell 脚本工具集，用于朗读 Markdown 文件（或其他文本文件）。它支持从指定行开始朗读，自动过滤 Markdown 标记（只保留文本），但会保留代码块内容，并通过智能停顿让语音输出更自然。同时通过 PID 文件管理确保同一时间只有一个朗读实例运行。

## 功能特点

- **朗读 Markdown 文件**：自动去除标题标记、粗体/斜体、链接、图片、行内代码等，只保留纯文本。
- **保留代码块**：代码块内容（包括代码）会被完整朗读，仅移除包裹的 ``` 行。
- **从指定行开始**：可以传入行号，从文件的某一行开始朗读。
- **智能停顿**：根据标题、列表、段落、代码块等结构自动插入长短不一的停顿，使语音更自然。
- **单实例运行**：通过 PID 文件控制，每次启动新朗读前会自动终止已有的朗读进程。
- **停止服务脚本**：提供独立的停止脚本，可随时终止当前朗读。

## 文件说明

- `speak_from_cursor.ps1` – 启动脚本。接收文件路径和行号，终止旧进程，然后以隐藏窗口启动服务脚本。
- `speak_service.ps1` – 服务脚本。执行实际的 Markdown 清理、停顿构建和语音朗读。
- `stop_service.ps1` – 停止脚本。读取 PID 文件并强制终止当前运行的朗读进程。

## 使用方法

1. 将三个脚本放在同一目录（例如 `C:\YourScripts\VSCodeSpeech\`）。
2. 确保系统已安装语音支持（Windows 自带），如需朗读中文请安装中文语音包。
3. 在 PowerShell 或命令提示符中调用启动脚本：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "C:\YourScripts\VSCodeSpeech\speak_from_cursor.ps1" -filePath "C:\YourDocuments\example.md" -lineNumber 10
```

- `-filePath`：要朗读的 Markdown 文件路径。
- `-lineNumber`：可选，起始行号（从 1 开始），默认为 1。

4. 如需停止当前朗读，运行停止脚本：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "C:\YourScripts\VSCodeSpeech\stop_service.ps1"
```

## 与 VS Code 快捷键集成

您可以将脚本绑定到 VS Code 的快捷键，实现一键朗读当前文件或光标位置。

### 配置步骤

1. **打开键盘快捷方式设置**  
   在 VS Code 中按 `Ctrl+K Ctrl+S` 打开键盘快捷方式页面。

2. **添加自定义快捷键**  
   点击右上角的 `{}` 图标（打开 `keybindings.json`），在配置文件中添加以下内容：

   ```json
   {
       "key": "ctrl+shift+r",          // 您喜欢的快捷键组合
       "command": "workbench.action.terminal.sendSequence",
       "args": {
           "text": "powershell -NoProfile -ExecutionPolicy Bypass -File \"C:\\YourScripts\\VSCodeSpeech\\speak_from_cursor.ps1\" -filePath \"${file}\" -lineNumber ${lineNumber}\u000D"
       },
       "when": "editorTextFocus && resourceLangId == 'markdown'"
   },
   {
       "key": "ctrl+shift+t",          // 停止朗读的快捷键
       "command": "workbench.action.terminal.sendSequence",
       "args": {
           "text": "powershell -NoProfile -ExecutionPolicy Bypass -File \"C:\\YourScripts\\VSCodeSpeech\\stop_service.ps1\"\u000D"
       },
       "when": "editorTextFocus"
   }
   ```

   **说明**：
   - `"${file}"` 会自动替换为当前文件的完整路径。
   - `"${lineNumber}"` 会自动替换为光标所在的行号。
   - `\u000D` 表示回车符，用于自动执行命令。
   - `"when"` 条件可以限制仅在 Markdown 文件中生效，您可以根据需要修改或删除。

3. **保存文件**，快捷键即可生效。

### 使用示例

- 打开一个 Markdown 文件，将光标定位到希望开始朗读的行。
- 按 `Ctrl+Shift+R`，脚本会自动朗读从当前行开始的内容。
- 如需停止朗读，按 `Ctrl+Shift+T`。

> **注意**：如果 VS Code 终端尚未打开，该命令会自动打开一个新终端并执行。您也可以修改为使用 `workbench.action.terminal.sendSequence` 以外的其他命令，例如直接调用外部命令，但此方法最简单。

## 依赖

- Windows 操作系统（使用 `System.Speech` 程序集）
- PowerShell 5.1 或更高版本
- 已安装的语音引擎（检查方式：在 PowerShell 中运行以下命令查看列表）

```powershell
Add-Type -AssemblyName System.Speech
$speaker = New-Object System.Speech.Synthesis.SpeechSynthesizer
$speaker.GetInstalledVoices() | ForEach-Object { $_.VoiceInfo.Name }
```

如需中文语音，请通过 Windows 设置添加“中文(中华人民共和国)”语言包。

## 注意事项

- 脚本必须保存为 **UTF-8 with BOM** 编码，否则中文注释或日志可能引起解析错误。
- 文件路径中的空格已做处理，可以正常使用。
- 朗读过程是同步阻塞的，朗读期间脚本进程会一直运行，可通过停止脚本强制终止。
- 日志文件 `speech_service_log.txt` 会生成在脚本同一目录，方便排查问题。

## 免责声明

本项目代码由 **AI（DeepSeek）** 辅助生成，并在人工指导下进行调整和测试。作者不对使用本脚本造成的任何直接或间接损失负责。请根据自身需求合理使用。