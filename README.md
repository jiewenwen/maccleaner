# Mac Dev Cleaner

> 一款保守、友好的 macOS 开发者清理脚本

[![License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-macOS-lightgrey.svg)](https://github.com)
[![Shell](https://img.shields.io/badge/shell-zsh-89e051.svg)](https://www.zsh.org/)

## 简介

`mac-dev-clean.zsh` 是一款面向 macOS 开发者的交互式磁盘清理工具，支持多种开发环境的缓存和临时文件清理。所有操作均通过交互菜单完成，无需记忆任何命令。

### 设计原则

| 原则 | 说明 |
|------|------|
| 🔒 **零 sudo** | 所有操作均在用户权限下完成，不触碰系统文件 |
| 🛡️ **默认保守** | 不自动删除个人文件（Downloads、Documents 等） |
| ⚠️ **高风险二次确认** | 对于不可逆操作，需要手动输入确认短语 |
| 💬 **交互式操作** | 每个清理动作在执行前都会询问用户 |
| 📝 **完整日志** | 所有命令及输出均记录到日志文件 |
| 👁️ **dry-run 支持** | 可预览将要执行的命令而不实际执行 |
| 🚫 **路径安全检查** | 内置危险路径黑名单，防止误删系统关键目录 |

## 快速开始

### 前置条件

- macOS 10.15 或更高版本
- zsh 5.0+（macOS 默认 Shell）

### 运行

```bash
# 交互式菜单模式
zsh mac-dev-clean.zsh

# 预览模式（只显示命令，不执行删除）
zsh mac-dev-clean.zsh --dry-run

# 查看帮助
zsh mac-dev-clean.zsh --help
```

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
│  8) 扫描常见空间占用                     │
│  9) 打开高风险目录，手动检查             │
│  0) 微信 / Telegram 缓存清理             │
│  a) 全部常规清理                         │
│  d) 切换 dry-run 模式                    │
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
- 扫描并删除项目中的 `node_modules`（高风险）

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

#### 8. 扫描常见空间占用

纯诊断功能，不执行任何删除。遍历常见大目录并显示各自的磁盘占用。

#### 9. 手动检查高风险目录

用 Finder 打开可能包含重要数据的目录（Downloads、Movies、Application Support 等），由用户自行判断和清理。

#### 0. 微信 / Telegram 缓存清理

清理即时通讯应用的缓存文件，支持 App Store 版和官网下载版：

- **微信**：清理 Caches、临时消息文件（图片/视频/文件）、头像缩略图缓存
- **Telegram**：清理 Caches、下载文件目录、Group Container 缓存
- ⚠️ 不会删除聊天记录数据库，但清理后的媒体文件需重新从服务器下载

## 日志

每次运行都会在 `~/Library/Logs/` 目录下生成带时间戳的日志文件：

```
~/Library/Logs/mac-dev-clean-20260707-143022.log
```

日志记录了所有执行过的命令及其完整输出，方便排查问题。

## 安全机制

### 路径黑名单

脚本内置了以下系统关键目录的黑名单，任何删除操作在真正执行前都会经过检查：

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

### 确认机制

| 风险等级 | 确认方式 | 示例 |
|---------|---------|------|
| 低风险 | yes/no 确认 | Xcode DerivedData 清理 |
| 中风险 | yes/no 确认（默认 no） | Gradle caches 删除 |
| 高风险 | 手动输入确认短语 | "DELETE ARCHIVES"、"DELETE DOCKER VOLUMES" |

## 项目结构

```
.
├── mac-dev-clean.zsh    # 主脚本（含完整注释）
└── README.md            # 本文件
```

## 常见问题

### Q: 脚本会删除我的个人文件吗？

**不会。** 脚本的设计原则是"默认不清理个人文件"。Downloads、Documents、Desktop 等个人目录不会被自动删除。唯一可能涉及个人文件的是菜单第 9 项，它只是用 Finder 打开目录让你自己查看。

### Q: 删除 Xcode DerivedData 会影响我的项目吗？

**不会丢失代码。** DerivedData 是 Xcode 的编译中间产物，删除后下次打开项目时 Xcode 会自动重新编译生成。不过首次编译会慢一些。

### Q: 删除 node_modules 后怎么办？

需要在对应项目目录下重新运行 `npm install`（或 `pnpm install` / `yarn install`）来恢复依赖。

### Q: dry-run 模式安全吗？

**完全安全。** dry-run 模式下脚本只会打印将要执行的命令，不会对系统做任何修改。

### Q: 清理微信/Telegram 缓存会删除聊天记录吗？

**不会。** 脚本只清理缓存目录（Caches、临时消息文件、缩略图等），不会触碰聊天记录数据库。但清理后聊天中的图片、视频、文件等需要重新从服务器下载才能查看。

### Q: 日志文件会一直增长吗？

每次运行生成一个新的日志文件。你可以定期清理 `~/Library/Logs/mac-dev-clean-*.log` 文件。

## 许可证

MIT License

## 贡献

欢迎提交 Issue 和 Pull Request。在提交 PR 前请确保：

1. 遵循脚本的设计原则（保守、安全、不滥用 sudo）
2. 为新增功能添加适当的风险等级确认机制
3. 更新代码注释
