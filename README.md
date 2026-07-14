# Mac Dev Cleaner

[![License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-macOS-lightgrey.svg)](https://www.apple.com/macos/)
[![Shell](https://img.shields.io/badge/shell-zsh-89e051.svg)](https://www.zsh.org/)
[![Version](https://img.shields.io/badge/version-1.2.0-blue.svg)]()

## 简介

`mac-dev-clean.zsh` 是一款面向 macOS 开发者的交互式磁盘清理工具，提供 **11 类清理能力**及空间扫描、Finder 手动检查、组合清理等辅助操作。所有操作均通过交互菜单完成，无需记忆任何命令。

### 设计原则

| 原则 | 说明 |
|------|------|
| 🔒 **零 sudo** | 所有操作均在用户权限下完成，不触碰系统文件 |
| 🛡️ **默认保守** | 不自动删除个人文件（Downloads、Documents 等） |
| ⚠️ **高风险二次确认** | 对于不可逆操作，需要手动输入确认短语 |
| 💬 **交互式操作** | 每个清理动作在执行前都会询问用户 |
| 📝 **完整日志** | 所有命令及输出均记录到日志文件 |
| 📊 **执行摘要** | 每次操作后显示命令数、失败数和空间变化 |
| 👁️ **dry-run 支持** | 可预览将要执行的命令而不实际执行 |
| 🚫 **路径安全检查** | 拦截系统关键目录及其子目录，防止误删 |

## 快速开始

### 前置条件

- macOS 10.15 或更高版本
- zsh 5.0+（macOS 默认 Shell）

### 运行

```bash
# 交互式菜单模式（脚本已可执行）
./mac-dev-clean.zsh

# 预览模式（只显示命令，不执行删除）
./mac-dev-clean.zsh --dry-run

# 查看帮助
./mac-dev-clean.zsh --help

# 查看版本
./mac-dev-clean.zsh --version
```

如果下载或解压后执行权限丢失，可先运行 `chmod +x mac-dev-clean.zsh`；也可直接使用 `zsh mac-dev-clean.zsh`。

### 首次使用建议

1. 先用 `--dry-run` 模式运行，了解脚本会执行哪些命令
2. 选择菜单 **1) 快速安全清理**，这是最安全的清理方式
3. 根据需要逐步探索其他清理选项

## 功能概览

```
┌──────────────────────────────────────────┐
│        Mac Dev Cleaner 菜单              │
├──────────────────────────────────────────┤
│  1) 快速安全清理（推荐）                 │
│  2) Xcode / Simulator 清理               │
│  3) Homebrew 清理                        │
│  4) Docker 清理                          │
│  5) Node / 前端清理                      │
│  6) Swift / iOS 依赖缓存清理             │
│  7) Python / Ruby / Java / Android 清理  │
│  8) Go / Rust / Flutter 清理             │
│  9) 编辑器 & IDE 缓存清理                │
│  0) 系统缓存 & 日志清理                  │
│  a) 微信 / Telegram 缓存清理             │
│  b) 扫描常见空间占用                     │
│  c) 打开高风险目录，手动检查             │
│  d) 全部常规清理                         │
│  e) 切换 dry-run 模式                    │
│  q) 退出                                 │
└──────────────────────────────────────────┘
```

### 各模块详解

#### 1. 快速安全清理（推荐）

一键执行所有低风险清理操作：

- ✅ Xcode DerivedData（编译产物，可重新生成）
- ✅ Xcode ModuleCache（模块缓存）
- ✅ 不可用的 iOS 模拟器
- ✅ Homebrew 过期包和孤立依赖
- ✅ npm/pnpm/yarn 缓存
- ✅ SwiftPM 缓存
- ❌ 不清理：Docker volumes、Xcode Archives、个人文件
- 💡 iOS DeviceSupport 旧版本符号文件请在菜单 9 中清理

#### 2. Xcode / Simulator 清理

- DerivedData 和 ModuleCache 清理
- 不可用模拟器设备删除
- 擦除所有模拟器内容（高风险，需二次确认）
- 按天数清理旧的 Xcode Archives（高风险，需二次确认）

#### 3. Homebrew 清理

- `brew cleanup -s`：彻底清理旧版本和缓存
- `brew autoremove`：移除孤立依赖
- `brew doctor`：诊断检查（只读，不做修改）

#### 4. Docker 清理

按风险从低到高提供四个级别：

1. Build cache 清理
2. 停止容器、未用网络、悬空镜像清理
3. 所有未使用镜像清理
4. 含 volumes 的完全清理（高风险，需二次确认）

每次操作前后均显示 `docker system df` 对比。

#### 5. Node / 前端清理

- npm cache verify / clean
- pnpm store prune
- yarn cache clean
- 扫描项目中的 `node_modules`，可选择“全部删除”或“逐项确认”（高风险）

#### 6. Swift / iOS 依赖缓存清理

- SwiftPM 缓存目录
- CocoaPods cache
- Carthage cache
- 扫描项目中的 `.build` 目录

#### 7. Python / Ruby / Java / Android 清理

- pip/pip3 cache purge
- gem cleanup 及 gem cache
- Gradle caches
- Maven local repository（高风险）
- Android SDK 目录（仅显示大小）

#### 8. Go / Rust / Flutter 清理

- **Go**：module cache（`~/go/pkg/mod`）、build cache（`~/Library/Caches/go-build`），支持 `go clean -cache -modcache`
- **Rust/Cargo**：registry cache（`~/.cargo/registry`）、git checkouts（`~/.cargo/git`）
- **Dart/Flutter**：pub cache（支持 `PUB_CACHE`，默认 `~/.pub-cache`）；新版 SDK 优先提供保守的 `cache gc`，也可选择彻底 `cache clean`
- **Conda**：包缓存目录（miniconda3/anaconda3/miniforge3），支持 `conda clean --all`

#### 9. 编辑器 & IDE 缓存清理

- **VS Code**：CachedData、Cache、CachedExtensions、CachedExtensionVSIXs（含 Insiders 和 Cursor 版本）
- **JetBrains IDE**：`~/Library/Caches/JetBrains` 全部缓存（IntelliJ、AppCode、Android Studio 等），需二次确认
- **iOS DeviceSupport**：Xcode 真机调试符号文件（每个版本约 2-5GB），支持保留最近 2 个版本
- **Xcode Previews**：SwiftUI Previews 缓存

#### 0. 系统缓存 & 日志清理

- **用户 Caches**（`~/Library/Caches`）：智能展示前 20 个占用最大的子目录，需二次确认
- **应用日志**（`~/Library/Logs`）：crash 报告、spin dump 等诊断文件
- **Quick Look 缩略图缓存**：自动检测多个 macOS 版本的缓存位置
- **字体注册缓存**
- **浏览器缓存**：Chrome、Safari、Firefox（各自独立确认）
- **iOS 备份**：仅显示大小和 Finder 打开入口，不自动删除
- **Mail 下载附件**：邮件查看时的附件缓存

#### a. 微信 / Telegram 缓存清理

清理即时通讯应用的缓存文件，支持 App Store 版和官网下载版：

- **微信**：清理 Caches、临时消息文件（图片/视频/文件）、头像缩略图缓存
- **Telegram**：清理 Caches、下载文件目录、Group Container 缓存
- ⚠️ 不会删除聊天记录数据库；`MessageTemp`/下载目录可能包含仅存本地的媒体，默认不清理

#### b. 扫描常见空间占用

纯诊断功能，不执行任何删除。遍历常见大目录并显示各自的磁盘占用，覆盖：用户目录、开发工具、语言生态（Go/Cargo/Flutter/Conda）、编辑器/IDE、即时通讯、系统日志、iOS 备份等。

#### c. 手动检查高风险目录

用 Finder 打开可能包含重要数据的目录（Downloads、Movies、Application Support、Containers、Xcode Archives 等），由用户自行判断和清理。

#### d. 全部常规清理

先执行一次快速安全清理，再进入 Python/Ruby/Java/Android、Go/Rust/Flutter、IDE、系统和通讯缓存模块。Homebrew、Node 和 SwiftPM 的基础清理不会重复执行；高风险项仍需单独确认。

## 日志

每次运行都会在 `~/Library/Logs/` 目录下生成带时间戳的日志文件：

```
~/Library/Logs/mac-dev-clean-20260714-143022-12345.log
```

文件名包含时间和进程 ID，避免同一秒启动多个实例时互相覆盖。日志记录了所有执行过的命令及其完整输出，方便排查问题。

## 安全机制

### 路径黑名单

脚本内置了以下系统关键目录的黑名单。这些目录会连同子目录一并拦截；`/Users` 下只允许当前用户 HOME 的子路径，并仅对 macOS 为当前用户分配的临时缓存目录例外放行。

| 黑名单路径 | 说明 |
|-----------|------|
| `/` | 根目录 |
| `$HOME` | 用户主目录 |
| `/Users` | 所有用户目录 |
| `/Library` | 系统资源库 |
| `/System` | 系统目录 |
| `/Applications` | 应用程序目录 |
| `/private` | 私有数据目录 |
| `/var` | 可变数据目录 |
| `/usr` | Unix 系统资源 |
| `/bin` | 系统二进制文件 |
| `/sbin` | 系统管理二进制文件 |
| `/opt` | 可选软件包目录 |
| `/dev`、`/cores`、`/Network`、`/nix` | 设备、转储、网络和 Nix 系统目录 |

### 确认机制

| 风险等级 | 确认方式 | 示例 |
|---------|---------|------|
| 低风险 | yes/no 确认 | Xcode DerivedData 清理、Go build cache |
| 中风险 | yes/no 确认（默认 no） | Gradle caches 删除、Cargo registry 清理 |
| 高风险 | 手动输入确认短语 | "DELETE ARCHIVES"、"DELETE DOCKER VOLUMES"、"DELETE JETBRAINS CACHES"、"CLEAR CACHES" |

`dry-run` 中不会执行修改命令，因此会自动跳过高风险确认短语，方便完整预览计划。

## 项目结构

```
.
├── mac-dev-clean.zsh    # 主脚本（含完整注释）
├── tests/
│   └── test_mac_dev_clean.zsh  # 安全守卫与删除语义回归测试
├── README.md            # 使用说明
└── LICENSE              # MIT 许可证
```

## 验证

回归测试只会在 macOS 用户临时目录中创建和删除测试数据：

```bash
zsh -n mac-dev-clean.zsh tests/test_mac_dev_clean.zsh
zsh tests/test_mac_dev_clean.zsh
```

## 常见问题

### Q: 脚本会删除我的个人文件吗？

**不会。** 脚本的设计原则是"默认不清理个人文件"。Downloads、Documents、Desktop 等个人目录不会被自动删除。菜单 c（手动检查）只会用 Finder 打开目录让你自己查看。

### Q: 删除 Xcode DerivedData 会影响我的项目吗？

**不会丢失代码。** DerivedData 是 Xcode 的编译中间产物，删除后下次打开项目时 Xcode 会自动重新编译生成。不过首次编译会慢一些。

### Q: 删除 iOS DeviceSupport 有什么影响？

**不影响开发。** iOS DeviceSupport 是真机调试时的符号文件，Xcode 重连对应 iOS 版本的设备时会自动重新下载。旧版本的符号文件通常可以安全删除。菜单 9 提供了保留最近 2 个版本的选项。

### Q: 清理 ~/Library/Caches 安全吗？

**通常可以重建，但不建议无差别频繁清空。** 清理前请退出相关应用。脚本会先列出占用最大的子目录，默认不清理，并要求输入确认短语。

### Q: 删除 node_modules 后怎么办？

需要在对应项目目录下重新运行 `npm install`（或 `pnpm install` / `yarn install`）来恢复依赖。

### Q: 清理 Go/Rust/Flutter 缓存后如何恢复？

- **Go**：下次 `go build` 会自动重新下载和编译
- **Cargo**：`cargo build` 会自动重新下载 crate
- **Flutter**：`flutter pub get` / `dart pub get` 可恢复
- **Conda**：`conda install` 会重新下载所需包

### Q: dry-run 模式安全吗？

**是的。** dry-run 模式下脚本只执行 `df`/`du` 等只读扫描，修改命令只会打印而不会执行。

### Q: 清理微信/Telegram 缓存会删除聊天记录吗？

**不会主动触碰聊天数据库。** 普通 Caches 可重建；但 `MessageTemp` 或下载目录可能存在仅保存于本地的媒体，脚本对这些项默认选择“否”。

### Q: 清理 JetBrains IDE 缓存会影响项目配置吗？

**不会。** JetBrains 缓存（索引、编译缓存等）与项目配置和许可证是分开存储的。删除后 IDE 首次启动时需要重建索引，启动会变慢。

### Q: 日志文件会一直增长吗？

每次运行生成一个新的日志文件。菜单 0 会特意保留所有 `mac-dev-clean` 日志，需要时可手动删除 `~/Library/Logs/mac-dev-clean-*.log`。

## 许可证

MIT License

## 贡献

欢迎提交 Issue 和 Pull Request。在提交 PR 前请确保：

1. 遵循脚本的设计原则（保守、安全、不滥用 sudo）
2. 为新增功能添加适当的风险等级确认机制
3. 更新代码注释
