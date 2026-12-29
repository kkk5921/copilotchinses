# GitHub Copilot 桌面端简体中文汉化

这是面向 **GitHub Copilot 桌面应用 1.8.0** 的非官方简体中文界面插件。它在运行时翻译应用界面文案，**不修改** `github.exe`、安装目录、签名或自动更新。

适用对象：Windows 上通过 winget `GitHub.CopilotApp` 安装的 Tauri + WebView2 版本。macOS 与 Linux 也提供同样的可逆安装方式。

## 为什么需要这个插件

- 官方应用目前只有英文界面，没有语言设置。
- `settings.json` 没有 `locale` / `language` 项。
- 安装目录没有语言包。
- 应用内的插件（computer-use、excel-agent、powerpoint-agent、powerpoint-copilot、word-agent 等）只能扩展智能体能力，不能改主界面语言。

因此本插件使用系统自带的 WebView 调试接口，把中文词典注入界面。代码、聊天内容、文件路径保持原文。

## 安全说明

- 不读取、不修改登录凭据、token、聊天记录或会话数据库。
- 不绕过身份验证、许可或代码签名。
- 调试端口只绑定 `127.0.0.1`，启动时自动选择空闲端口，并且只在用本插件启动器打开应用时存在。
- 注入前会确认该端口属于 GitHub Copilot 的 WebView，不会连接到 Cursor 或其他应用的检查器。
- 如果汉化没有生效，启动器会弹出错误，而不会假装成功。
- 用官方原来的 “GitHub Copilot” 图标启动，界面仍是英文。
- 卸载后只删除本插件文件和“GitHub Copilot 中文”快捷方式。

本机其他以当前用户运行的程序，在调试端口开启期间理论上可以访问该 WebView。请只在自己信任的电脑上使用。

## Windows 安装（优先）

已核对的用户环境：

- 版本：1.8.0
- 安装路径：`D:\18036\github\GitHub Copilot`
- 可执行文件：`D:\18036\github\GitHub Copilot\github.exe`

### 安装

1. 完全退出 GitHub Copilot（包括托盘图标）。
2. 打开 PowerShell，进入本仓库目录。
3. 运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

安装程序会：

- 从注册表和常见路径查找 `github.exe`（包含上述 `D:\18036\...` 路径）
- 把插件复制到 `%LOCALAPPDATA%\GitHubCopilotZhHans`
- 在开始菜单和桌面创建 **GitHub Copilot 中文** 快捷方式

### 使用

1. 确认官方 Copilot 已退出。
2. 双击 **GitHub Copilot 中文**。
3. 登录页、侧边栏、设置等主界面应显示简体中文。

Windows 启动器使用系统自带的 PowerShell 注入，不需要 Node.js。若 19222 等端口已被 Cursor 占用，启动器会改用其他空闲端口，不会关闭 Cursor。若之前已经安装过本插件，请重新运行 `install.ps1`，再用“GitHub Copilot 中文”启动。

### 卸载

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\uninstall.ps1
```

然后用原来的 GitHub Copilot 图标启动，即可回到英文界面。

## Linux

需要 Node.js 22+。

```bash
bash scripts/install.sh
bash "${XDG_DATA_HOME:-$HOME/.local/share}/github-copilot-zh-hans/launch.sh"
```

卸载：

```bash
bash "${XDG_DATA_HOME:-$HOME/.local/share}/github-copilot-zh-hans/uninstall.sh"
```

如果可执行文件不在 PATH 中：

```bash
COPILOT_BIN=/usr/bin/github bash "${XDG_DATA_HOME:-$HOME/.local/share}/github-copilot-zh-hans/launch.sh"
```

## macOS

需要 Node.js 22+。不要修改已签名的 `GitHub Copilot.app`。

```bash
bash scripts/install-macos.sh
bash "$HOME/Library/Application Support/GitHubCopilotZhHans/launch-macos.sh"
```

卸载：

```bash
bash "$HOME/Library/Application Support/GitHubCopilotZhHans/uninstall-macos.sh"
```

如果正式版没有开放 WebKit 检查器，启动器会无法注入。这时请继续使用官方英文界面，不要对应用包做二进制修补。

## 翻译范围

会翻译：登录页、侧边栏、设置、命令面板、常用按钮、会话模式名称、辅助功能页等主界面文案。

不会翻译：

- 聊天内容和模型回复
- 代码块、终端输出
- 文件路径、仓库名、URL
- 用户输入

未收录的新文案会保持英文。可编辑 `src/dictionary.json` 后重新安装。

## 已知限制

- 必须用本插件的启动器打开，才会出现中文。
- 原生托盘菜单、系统文件选择框可能仍是英文。
- 应用升级后若界面文案变化，需要补充词典。
- 图片或图标里的英文无法替换。

## 开发

```bash
node tests/test-dictionary.mjs
node tests/test-endpoint.mjs
```
