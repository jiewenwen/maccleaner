#!/bin/zsh
#===============================================================================
# mac-dev-clean.zsh — macOS 开发者清理脚本
#===============================================================================
#
# 功能概述：
#   一款面向 macOS 开发者的交互式磁盘清理工具，支持多种开发环境的缓存和
#   临时文件清理，包括 Xcode、Homebrew、Docker、Node.js、Swift/iOS、
#   Python/Ruby/Java/Android、Go/Rust/Flutter、编辑器/IDE、系统缓存/日志、
#   即时通讯缓存等。
#
# 设计原则：
#   1. 零 sudo：所有操作均在用户权限下完成，不触碰系统文件。
#   2. 默认保守：不自动删除个人文件（如 Downloads、Documents 等）。
#   3. 高风险二次确认：对于不可逆操作（如删除 Archives、Docker volumes、
#      node_modules、Maven 仓库等），需要用户手动输入确认短语。
#   4. 交互式操作：所有清理动作在执行前都会询问用户。
#   5. 完整日志：所有命令及其输出均记录到 ~/Library/Logs/ 下的日志文件。
#   6. dry-run 支持：可通过 --dry-run 参数预览将要执行的命令而不实际执行。
#   7. 路径安全检查：内置危险路径黑名单，防止误删系统关键目录。
#
# 用法：
#   zsh mac-dev-clean.zsh              # 交互式菜单模式
#   zsh mac-dev-clean.zsh --dry-run    # 预览模式（只显示命令，不执行）
#   zsh mac-dev-clean.zsh --help       # 显示帮助信息
#
# 兼容性：macOS 10.15+，需要 zsh 5.0+
#===============================================================================

# ---- 初始化运行环境 ----
# emulate -R zsh：以 zsh 原生模式运行，避免受用户环境别名/函数干扰
emulate -R zsh
# NO_NOMATCH：当 glob 匹配不到文件时，保留原始模式字符串而不是报错
setopt NO_NOMATCH

# ---- 脚本元信息 ----
APP_NAME="Mac Dev Cleaner"
VERSION="1.2.0"

# ---- 日志配置 ----
# 所有日志文件存放在 ~/Library/Logs/ 下，按时间戳命名
LOG_DIR="$HOME/Library/Logs"
TIMESTAMP="$(date +"%Y%m%d-%H%M%S")"
LOG_FILE="$LOG_DIR/mac-dev-clean-$TIMESTAMP-$$.log"

# ---- 运行统计 ----
# 用于在每个菜单操作结束后给出清晰的执行摘要
COMMANDS_EXECUTED=0
COMMANDS_PLANNED=0
COMMANDS_FAILED=0

# ---- dry-run 模式开关 ----
# 0 = 正常模式（实际执行删除）
# 1 = dry-run 模式（只打印命令，不执行任何修改操作）
DRY_RUN=0

#===============================================================================
# 工具函数：命令检测
#===============================================================================

# has_cmd <命令名> — 检测系统中是否存在某个命令
# 返回 0 表示存在，返回 1 表示不存在
# 用法：if has_cmd brew; then ... fi
has_cmd() {
  command -v "$1" >/dev/null 2>&1
}

#===============================================================================
# 终端颜色初始化
#===============================================================================
# 仅在标准输出是终端（-t 1）且 tput 可用时才启用颜色
# 如果输出被重定向到文件或管道，则禁用颜色，避免输出乱码
if [[ -t 1 ]] && has_cmd tput; then
  BOLD="$(tput bold 2>/dev/null)"         # 粗体
  RESET="$(tput sgr0 2>/dev/null)"        # 重置所有样式
  GREEN="$(tput setaf 2 2>/dev/null)"     # 绿色（成功）
  YELLOW="$(tput setaf 3 2>/dev/null)"    # 黄色（警告）
  RED="$(tput setaf 1 2>/dev/null)"       # 红色（错误）
  BLUE="$(tput setaf 4 2>/dev/null)"      # 蓝色（信息）
else
  BOLD=""; RESET=""; GREEN=""; YELLOW=""; RED=""; BLUE=""
fi

#===============================================================================
# 输出格式化函数
#===============================================================================
# 这些函数封装了带颜色/图标的输出，使脚本输出整洁且可读

# line — 打印一条分隔线
line() { print -r -- "────────────────────────────────────────"; }

# info — 蓝色 ℹ 图标，用于一般信息提示
info() { print -r -- "${BLUE}ℹ${RESET} $*"; }

# ok — 绿色 ✓ 图标，用于操作成功的反馈
ok() { print -r -- "${GREEN}✓${RESET} $*"; }

# warn — 黄色 ⚠ 图标，用于警告信息
warn() { print -r -- "${YELLOW}⚠${RESET} $*"; }

# err — 红色 ✗ 图标，用于错误信息

err() { print -r -- "${RED}✗${RESET} $*"; }

# muted — 缩进灰色文字，用于辅助说明
muted() { print -r -- "  $*"; }

# section — 打印带分隔线的章节标题
section() {
  print ""
  line
  print -r -- "${BOLD}$*${RESET}"
  line
}

#===============================================================================
# 用户交互函数
#===============================================================================

# pause_enter — 暂停并等待用户按回车键继续
# 在每个菜单操作执行完毕后调用，让用户有时间查看输出结果
pause_enter() {
  local dummy
  print ""
  if ! read "dummy?按回车继续..." </dev/tty; then
    print ""
    warn "输入已结束，即将退出。"
    return 1
  fi
}

# ask_yes — 显示 yes/no 提示并读取用户输入
# 参数：
#   $1 - 提示文本
#   $2 - 默认值（可选，默认 "n"）
# 返回 0 表示用户选择 yes，返回 1 表示 no
# 支持中英文输入：y/yes/是/好/好的 均视为 yes
ask_yes() {
  local question="$1"
  local default="${2:-n}"
  local suffix answer

  # 根据默认值决定显示的提示后缀
  if [[ "$default" == "y" ]]; then
    suffix="Y/n"
  else
    suffix="y/N"
  fi

  while true; do
    if ! read "answer?$question [$suffix] " </dev/tty; then
      print ""
      warn "未读取到输入，按“否”处理。"
      return 1
    fi
    answer="${answer:-$default}"
    case "${answer:l}" in
      y|yes|是|好|好的) return 0 ;;
      n|no|否|不|不用) return 1 ;;
      *) warn "请输入 y 或 n。" ;;
    esac
  done
}

# ask_type_to_confirm — 高风险操作的二次确认
# 要求用户手动输入指定的确认短语（如 "DELETE ARCHIVES"）
# 防止用户习惯性按 y 导致误删重要数据
# 参数：
#   $1 - 需要用户输入的确认短语
#   $2 - 警告提示文本
# 返回 0 表示输入匹配，返回 1 表示不匹配
ask_type_to_confirm() {
  local phrase="$1"
  local warning_text="$2"
  local answer
  warn "$warning_text"

  # 预览模式不会真正删除，无需反复输入高风险确认语。
  if (( DRY_RUN )); then
    info "dry-run：已跳过确认短语 '$phrase'，仅展示计划。"
    return 0
  fi

  if ! read "answer?请输入 '$phrase' 继续：" </dev/tty; then
    print ""
    warn "未读取到输入，已取消。"
    return 1
  fi
  [[ "$answer" == "$phrase" ]]
}

# expand_user_path — 展开路径中的波浪号（~）
# 将 ~ 和 ~/xxx 转换为绝对路径，用于用户输入的路径解析
# 参数：$1 - 可能包含 ~ 的路径字符串
expand_user_path() {
  local p="$1"
  case "$p" in
    "~") print -r -- "$HOME" ;;
    "~/"*) print -r -- "$HOME/${p#\~/}" ;;
    *) print -r -- "$p" ;;
  esac
}

#===============================================================================
# 路径安全守卫
#===============================================================================
# 为防止误删系统关键目录，脚本内置了危险路径黑名单。
# 任何由脚本直接执行的文件/目录删除，都会在执行前经过 guard_path 检查。

# path_is_within — 判断路径是否等于或位于指定目录下
path_is_within() {
  local candidate_path="$1"
  local parent="$2"
  [[ -n "$parent" ]] || return 1
  [[ "$candidate_path" == "$parent" || "$candidate_path" == "$parent"/* ]]
}

# is_user_temp_path — 识别 macOS 为当前用户分配的临时/缓存目录
# 这些目录通常在 /private/var/folders 下，是系统路径守卫的唯一例外。
is_user_temp_path() {
  local candidate_path="$1"
  local temp_path cache_path

  temp_path="${TMPDIR:-}"
  [[ -n "$temp_path" ]] && temp_path="${temp_path:A}"
  cache_path="$(getconf DARWIN_USER_CACHE_DIR 2>/dev/null)"
  [[ -n "$cache_path" ]] && cache_path="${cache_path:A}"

  path_is_within "$candidate_path" "${temp_path%/}" && return 0
  path_is_within "$candidate_path" "${cache_path%/}" && return 0
  return 1
}

# is_dangerous_path — 判断给定路径是否属于系统关键目录
# 参数：$1 - 要检查的路径（自动解析为绝对路径并去除末尾斜杠）
# 返回 0 表示危险（禁止操作），返回 1 表示安全（允许操作）
# 黑名单包括系统关键目录及其所有子目录，但允许当前用户的临时目录。
is_dangerous_path() {
  local raw="$1"
  local p protected home_path

  # 必须在 :A 解析前检查空字符串，否则空路径会被解析成当前目录。
  [[ -z "$raw" ]] && return 0

  p="${raw:A}"        # :A 修饰符将路径解析为绝对路径
  p="${p%/}"           # 去除末尾斜杠，统一比较格式
  home_path="${HOME:A}"
  home_path="${home_path%/}"

  [[ -z "$p" ]] && return 0
  [[ "$p" == "/" ]] && return 0
  [[ "$p" == "$home_path" ]] && return 0

  # /Users 下只允许当前 HOME 的子路径，拒绝其他用户和 Shared 目录。
  if path_is_within "$p" "/Users" && ! path_is_within "$p" "$home_path"; then
    return 0
  fi

  for protected in /Library /System /Applications /usr /bin /sbin /opt /private /var /dev /cores /Network /nix; do
    if path_is_within "$p" "$protected"; then
      # Quick Look 等用户缓存在 /private/var/folders 下，仅放行当前用户的专属目录。
      if [[ "$protected" == "/private" || "$protected" == "/var" ]] && is_user_temp_path "$p"; then
        return 1
      fi
      return 0
    fi
  done

  return 1
}

# guard_path — 路径安全守卫，在删除操作前调用
# 如果路径在黑名单中，打印错误并拒绝操作
# 参数：$1 - 要检查的路径
# 返回 0 表示安全，返回 1 表示已拒绝
guard_path() {
  local p="$1"
  if is_dangerous_path "$p"; then
    err "拒绝操作危险路径：$p"
    return 1
  fi
  return 0
}

#===============================================================================
# 命令执行与日志记录
#===============================================================================

# run_cmd — 执行命令并记录到日志
# 所有通过此函数执行的命令都会：
#   1. 在终端打印命令本身
#   2. 将命令和输出追加到日志文件
#   3. 在 dry-run 模式下只预览不执行
#   4. 执行完毕后报告成功或失败状态
# 参数：$@ - 要执行的命令及其参数
# 返回：命令的真实退出码
run_cmd() {
  local rendered="${(j: :)${(q)@}}"
  print -r -- "→ $rendered" | tee -a "$LOG_FILE"

  if (( DRY_RUN )); then
    (( COMMANDS_PLANNED += 1 ))
    muted "dry-run：仅预览，不执行。"
    return 0
  fi

  (( COMMANDS_EXECUTED += 1 ))
  # 执行命令，stdout 和 stderr 合并后同时输出到终端和日志
  "$@" 2>&1 | tee -a "$LOG_FILE"
  # 使用 pipestatus 获取管道中第一个命令（即实际命令）的退出码
  local exit_code=${pipestatus[1]}

  if (( exit_code == 0 )); then
    ok "完成"
  else
    (( COMMANDS_FAILED += 1 ))
    warn "命令返回非 0 状态：$exit_code"
  fi
  return $exit_code
}

# init_logging — 在参数和运行环境检查通过后才创建日志
# 这样 --help / --version 不会在用户目录留下空文件。
init_logging() {
  LOG_DIR="$HOME/Library/Logs"
  LOG_FILE="$LOG_DIR/mac-dev-clean-$TIMESTAMP-$$.log"

  if ! mkdir -p "$LOG_DIR" 2>/dev/null || ! : > "$LOG_FILE" 2>/dev/null; then
    err "无法创建日志文件：$LOG_FILE"
    return 1
  fi
}

# validate_environment — 在任何清理前验证平台、HOME 和交互终端
validate_environment() {
  autoload -Uz is-at-least
  if ! is-at-least 5.0 "$ZSH_VERSION"; then
    err "需要 zsh 5.0 或更高版本，当前为 $ZSH_VERSION。"
    return 1
  fi

  if [[ "$(uname -s 2>/dev/null)" != "Darwin" ]]; then
    err "此脚本仅支持 macOS，已拒绝运行。"
    return 1
  fi

  if [[ -z "$HOME" || "$HOME" != /* || "$HOME" == "/" || ! -d "$HOME" ]]; then
    err "HOME 目录无效，已拒绝运行：${HOME:-<空>}"
    return 1
  fi

  if [[ ! -r /dev/tty || ! -w /dev/tty ]]; then
    err "需要可交互终端。请在 Terminal 或 iTerm 中运行此脚本。"
    return 1
  fi
}

# disk_free_kb / human_kb — 用于计算一次操作前后的可用空间变化
disk_free_kb() {
  df -Pk / 2>/dev/null | awk 'NR == 2 { print $4; exit }'
}

human_kb() {
  local kb="${1:-0}"
  awk -v kb="$kb" 'BEGIN {
    if (kb >= 1048576) printf "%.2f GB", kb / 1048576;
    else if (kb >= 1024) printf "%.1f MB", kb / 1024;
    else printf "%d KB", kb;
  }'
}

# run_menu_action — 统一执行菜单功能，并给出命令数、失败数和空间变化
run_menu_action() {
  local action="$1"
  local before_kb after_kb delta_kb
  local executed_delta planned_delta failed_delta
  local start_executed=$COMMANDS_EXECUTED
  local start_planned=$COMMANDS_PLANNED
  local start_failed=$COMMANDS_FAILED
  local action_status

  (( ! DRY_RUN )) && before_kb="$(disk_free_kb)"
  "$action"
  action_status=$?
  (( ! DRY_RUN )) && after_kb="$(disk_free_kb)"

  section "本次结果"
  executed_delta=$(( COMMANDS_EXECUTED - start_executed ))
  planned_delta=$(( COMMANDS_PLANNED - start_planned ))
  failed_delta=$(( COMMANDS_FAILED - start_failed ))
  if (( DRY_RUN )); then
    info "预览了 $planned_delta 条操作命令，未修改任何数据。"
  else
    if (( executed_delta == 0 )); then
      info "本次未执行清理命令。"
    else
      info "已执行 $executed_delta 条操作命令，失败 $failed_delta 条。"
    fi
    if (( executed_delta > 0 )) && [[ "$before_kb" == <-> && "$after_kb" == <-> ]]; then
      delta_kb=$(( after_kb - before_kb ))
      if (( delta_kb > 0 )); then
        ok "磁盘可用空间增加约 $(human_kb "$delta_kb")。"
      else
        muted "磁盘可用空间暂无明显变化（APFS 统计可能延迟）。"
      fi
    fi
  fi
  muted "日志：$LOG_FILE"

  return $action_status
}

# show_disk_space — 显示当前磁盘使用情况
# 使用 df -h 查看根分区的可用空间
show_disk_space() {
  section "磁盘空间"
  df -h / | tee -a "$LOG_FILE"
}

# print_size — 打印指定路径的磁盘占用大小
# 参数：
#   $1 - 文件或目录路径
#   $2 - 显示标签
# 如果路径不存在则提示"不存在"，如果无法读取大小则提示"无法读取"
print_size() {
  local target_path="$1"
  local label="$2"
  local size

  if [[ -e "$target_path" || -L "$target_path" ]]; then
    # du -sh 输出格式为 "大小\t路径"，用 zsh 参数扩展截取第一列
    local du_out
    du_out="$(du -sh "$target_path" 2>/dev/null)"
    size="${du_out%%$'\t'*}"
    [[ -z "$size" ]] && size="无法读取"
    muted "$label: $size"
    muted "路径: $target_path"
  else
    muted "$label: 不存在"
    muted "路径: $target_path"
  fi
}

#===============================================================================
# 删除操作函数（按交互级别分层）
#===============================================================================
# 脚本提供四个层级的删除函数，从最宽松到最严格：
#   remove_path_noask          — 直接删除（无确认），内部使用
#   remove_dir_contents_noask  — 删除目录内容（无确认），内部使用
#   remove_path_interactive    — 带 yes/no 确认的路径删除
#   remove_dir_contents_interactive — 带 yes/no 确认的目录内容清理
# 所有删除函数都会先经过 guard_path 安全检查。

# remove_path_noask — 直接删除指定路径（文件/目录/符号链接）
# 不询问用户，用于已经过确认的内部调用
# 参数：
#   $1 - 要删除的路径
#   $2 - 显示标签（可选，默认使用路径本身）
remove_path_noask() {
  local target_path="$1"
  local label="${2:-$1}"

  # 路径不存在则跳过
  if [[ ! -e "$target_path" && ! -L "$target_path" ]]; then
    muted "$label 不存在，跳过。"
    return 0
  fi

  # 安全检查：确保不是系统关键目录
  guard_path "$target_path" || return 1
  print_size "$target_path" "$label"
  run_cmd rm -rf -- "$target_path"
}

# remove_dir_contents_noask — 删除目录下的所有内容，但保留目录本身
# 不询问用户，用于已经过确认的内部调用
# 参数：
#   $1 - 目标目录路径
#   $2 - 显示标签（可选）
# 实现：使用 find -mindepth 1 -maxdepth 1 只匹配一级子项
remove_dir_contents_noask() {
  local dir="$1"
  local label="${2:-$1}"

  if [[ ! -d "$dir" ]]; then
    muted "$label 不存在，跳过。"
    return 0
  fi

  guard_path "$dir" || return 1
  print_size "$dir" "$label"
  # -mindepth 1 跳过目录自身，-maxdepth 1 只处理直接子项
  run_cmd find "$dir" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
}

# remove_dir_contents_interactive — 交互式清理目录内容
# 先显示大小，询问用户确认后再执行
# 参数：
#   $1 - 目标目录路径
#   $2 - 显示标签
#   $3 - 默认选择（可选，默认 "n"）
remove_dir_contents_interactive() {
  local dir="$1"
  local label="$2"
  local default="${3:-n}"

  if [[ ! -d "$dir" ]]; then
    muted "$label 不存在，跳过。"
    return 0
  fi

  print_size "$dir" "$label"
  if ask_yes "清理 $label？" "$default"; then
    remove_dir_contents_noask "$dir" "$label"
  else
    muted "跳过 $label。"
  fi
}

# remove_path_interactive — 交互式删除路径
# 先显示大小，询问用户确认后再执行
# 参数：
#   $1 - 要删除的路径
#   $2 - 显示标签
#   $3 - 默认选择（可选，默认 "n"）
remove_path_interactive() {
  local target_path="$1"
  local label="$2"
  local default="${3:-n}"

  if [[ ! -e "$target_path" && ! -L "$target_path" ]]; then
    muted "$label 不存在，跳过。"
    return 0
  fi

  print_size "$target_path" "$label"
  if ask_yes "删除 $label？" "$default"; then
    remove_path_noask "$target_path" "$label"
  else
    muted "跳过 $label。"
  fi
}

#===============================================================================
# 清理功能模块
#===============================================================================

#===============================================================================
# 1. safe_quick_cleanup — 快速安全清理（推荐新手使用）
#===============================================================================
# 一键执行所有低风险清理操作，包括：
#   - Xcode DerivedData 和 ModuleCache（可重新生成）
#   - 不可用的 iOS 模拟器
#   - Homebrew 过期包和孤立依赖
#   - npm/pnpm/yarn 包管理器缓存
#   - SwiftPM 缓存
#   - 可选：Docker build cache
# 不会触碰：Docker volumes、Xcode Archives、Downloads、个人文件
# 提示：iOS DeviceSupport 旧版本符号文件请在菜单 9（编辑器 & IDE 缓存）中清理
safe_quick_cleanup() {
  local already_confirmed="${1:-0}"

  section "快速安全清理"
  info "将清理：Xcode DerivedData、Xcode ModuleCache、不可用模拟器、Homebrew 旧包、常见包管理器缓存。"
  info "不会清理：Docker volumes、Xcode Archives、Downloads、Application Support、项目源码。"

  if (( ! already_confirmed )) && ! ask_yes "开始快速安全清理？" "y"; then
    return 0
  fi

  # Xcode DerivedData：编译中间产物，删除后下次构建会自动重新生成
  remove_dir_contents_noask "$HOME/Library/Developer/Xcode/DerivedData" "Xcode DerivedData"
  # Xcode ModuleCache：Swift/ObjC 模块缓存，可安全删除
  remove_path_noask "$HOME/Library/Developer/Xcode/ModuleCache.noindex" "Xcode ModuleCache.noindex"

  # 删除已卸载的模拟器运行时对应的不可用设备
  if has_cmd xcrun; then
    run_cmd xcrun simctl delete unavailable
  else
    muted "未找到 xcrun，跳过模拟器清理。"
  fi

  # Homebrew：清理旧版本公式和自动移除孤立依赖
  if has_cmd brew; then
    run_cmd brew cleanup -s    # -s 更彻底地清理，包括清理缓存
    run_cmd brew autoremove     # 移除不再被依赖的包
  else
    muted "未找到 Homebrew，跳过 brew 清理。"
  fi

  # Node.js 生态：各包管理器的缓存验证/清理
  if has_cmd npm; then
    run_cmd npm cache verify
  else
    muted "未找到 npm，跳过 npm cache verify。"
  fi

  if has_cmd pnpm; then
    run_cmd pnpm store prune     # 清理 pnpm 全局存储中不再引用的包
  else
    muted "未找到 pnpm，跳过 pnpm store prune。"
  fi

  if has_cmd yarn; then
    run_cmd yarn cache clean
  else
    muted "未找到 yarn，跳过 yarn cache clean。"
  fi

  # Swift Package Manager 缓存
  remove_path_noask "$HOME/Library/Caches/org.swift.swiftpm" "SwiftPM cache"
  remove_path_noask "$HOME/Library/org.swift.swiftpm/cache" "SwiftPM repository cache"

  # Docker build cache（可选，因为会影响下次构建速度）
  if has_cmd docker; then
    if ask_yes "顺便清理 Docker build cache？这通常安全，但下次构建会变慢。" "n"; then
      run_cmd docker builder prune -f
    fi
  fi
}

#===============================================================================
# clean_xcode_archives — Xcode Archives 归档清理（高风险）
#===============================================================================
# Archives 是 Xcode 打包时生成的 .xcarchive 文件，包含 dSYM 符号文件。
# 删除旧归档可能导致无法对线上版本的 crash 日志进行符号化。
# 此函数支持按天数过滤，只删除早于指定天数的归档。
clean_xcode_archives() {
  local archives="$HOME/Library/Developer/Xcode/Archives"
  local days answer
  local -a candidates    # 存储符合条件的归档路径

  if [[ ! -d "$archives" ]]; then
    muted "Xcode Archives 不存在，跳过。"
    return 0
  fi

  print_size "$archives" "Xcode Archives"
  warn "Archives 可能包含线上版本的 dSYM。删除后，旧 crash 可能不方便符号化。"

  if ! ask_yes "只删除早于指定天数的 .xcarchive？" "n"; then
    muted "跳过 Xcode Archives。"
    return 0
  fi

  # 让用户指定保留天数，默认 90 天
  if ! read "days?保留最近多少天的 Archives？[90] " </dev/tty; then
    print ""
    warn "未读取到输入，已跳过 Archives。"
    return 1
  fi
  days="${days:-90}"

  # 验证输入是否为纯数字
  if [[ ! "$days" =~ '^[0-9]+$' ]]; then
    warn "天数必须是数字，已跳过。"
    return 1
  fi

  # 使用 find 查找早于指定天数的 .xcarchive 目录
  # -mtime +N 表示修改时间早于 N 天前
  # -prune 阻止 find 递归进入 .xcarchive 内部
  while IFS= read -r answer; do
    candidates+=("$answer")
  done < <(find "$archives" -type d -name "*.xcarchive" -mtime +"$days" -prune -print 2>/dev/null)

  if (( ${#candidates[@]} == 0 )); then
    ok "没有找到早于 $days 天的 .xcarchive。"
    return 0
  fi

  # 列出将要删除的归档，让用户确认
  warn "将删除以下归档："
  for answer in "${candidates[@]}"; do
    muted "$answer"
  done

  # 高风险操作：要求用户输入确认短语
  if ask_type_to_confirm "DELETE ARCHIVES" "这是不可逆删除。"; then
    for answer in "${candidates[@]}"; do
      remove_path_noask "$answer" "Xcode Archive"
    done
  else
    muted "确认文字不匹配，跳过 Archives。"
  fi
}

#===============================================================================
# 2. clean_xcode — Xcode / Simulator 完整清理菜单
#===============================================================================
# 提供 Xcode 开发环境相关的所有清理选项：
#   - DerivedData（编译产物）
#   - ModuleCache（模块缓存）
#   - 不可用模拟器设备
#   - 擦除所有模拟器内容（高风险，需二次确认）
#   - Archives 归档清理（高风险，需二次确认）
clean_xcode() {
  section "Xcode / Simulator 清理"

  # DerivedData：Xcode 编译中间文件，默认建议清理
  remove_dir_contents_interactive "$HOME/Library/Developer/Xcode/DerivedData" "Xcode DerivedData" "y"
  # ModuleCache.noindex：Swift/ObjC 模块预编译缓存
  remove_path_interactive "$HOME/Library/Developer/Xcode/ModuleCache.noindex" "Xcode ModuleCache.noindex" "y"

  # 删除不可用的模拟器（已卸载对应运行时的设备定义）
  if has_cmd xcrun; then
    if ask_yes "删除不可用的 iOS Simulator 设备？" "y"; then
      run_cmd xcrun simctl delete unavailable
    fi
  else
    muted "未找到 xcrun，跳过 Simulator 清理。"
  fi

  # CoreSimulator 目录包含所有模拟器数据和镜像
  print_size "$HOME/Library/Developer/CoreSimulator" "CoreSimulator 总目录"
  warn "脚本不会默认擦除所有模拟器数据，因为里面可能有 App 沙盒、登录态、测试数据。"
  if has_cmd xcrun && ask_yes "需要擦除所有模拟器内容吗？" "n"; then
    # 高风险操作，需二次输入确认
    if ask_type_to_confirm "ERASE SIMULATORS" "如确实想擦除所有模拟器内容，可继续。"; then
      run_cmd xcrun simctl erase all
    else
      muted "确认文字不匹配，跳过擦除所有模拟器。"
    fi
  else
    muted "跳过擦除所有模拟器。"
  fi

  # 清理 Xcode Archives
  clean_xcode_archives
}

#===============================================================================
# 3. clean_homebrew — Homebrew 包管理器清理
#===============================================================================
# 提供 Homebrew 常规维护操作：
#   - brew cleanup -s：清理所有 formulae 的旧版本及缓存
#   - brew autoremove：移除不再被依赖的包
#   - brew doctor：检查 Homebrew 配置问题（只读，不做修改）
clean_homebrew() {
  section "Homebrew 清理"

  if ! has_cmd brew; then
    warn "未找到 brew。"
    return 0
  fi

  # 获取并显示 Homebrew 缓存目录大小
  local cache_path
  cache_path="$(brew --cache 2>/dev/null)"
  [[ -n "$cache_path" ]] && print_size "$cache_path" "Homebrew cache"

  # cleanup -s：-s 选项会同时清理缓存文件，比默认更彻底
  if ask_yes "执行 brew cleanup -s？" "y"; then
    run_cmd brew cleanup -s
  fi

  if ask_yes "执行 brew autoremove？" "y"; then
    run_cmd brew autoremove
  fi

  # brew doctor 只做诊断，不做任何修改，默认不运行
  if ask_yes "执行 brew doctor？这只做检查，不清理。" "n"; then
    run_cmd brew doctor
  fi
}

#===============================================================================
# 4. clean_docker — Docker 清理菜单
#===============================================================================
# 按风险从低到高提供 Docker 清理选项：
#   - Build cache 清理（低风险，影响下次构建速度）
#   - system prune -f（中风险，清理停止容器、未用网络、悬空镜像）
#   - system prune -a -f（中高风险，清理所有未使用的镜像）
#   - system prune -a --volumes -f（高风险，含 volumes，需二次确认）
# 每次操作前后都执行 docker system df 显示占用变化
clean_docker() {
  section "Docker 清理"

  if ! has_cmd docker; then
    warn "未找到 docker。"
    return 0
  fi

  # 显示清理前的 Docker 磁盘占用概览
  run_cmd docker system df

  # 第一级：清理 build cache
  if ask_yes "清理 Docker build cache？" "y"; then
    run_cmd docker builder prune -f
  fi

  # 第二级：清理停止的容器、未使用的网络、悬空镜像（dangling images）
  # 不含 volumes，相对安全
  if ask_yes "清理停止容器、未使用网络、悬空镜像和 build cache？不含 volumes。" "n"; then
    run_cmd docker system prune -f
  fi

  # 第三级：清理所有未被任何容器引用的镜像（包括非悬空镜像）
  # 相当于 docker system prune -a
  if ask_yes "清理所有未被容器使用的镜像？相当于 docker system prune -a，不含 volumes。" "n"; then
    run_cmd docker system prune -a -f
  fi

  # 第四级（高风险）：清理 Docker volumes
  # Volumes 可能包含数据库、缓存等重要开发数据
  warn "Docker volumes 常保存数据库、Redis、MinIO、Elasticsearch 等开发数据。"
  if ask_yes "需要清理 Docker volumes 吗？" "n"; then
    if ask_type_to_confirm "DELETE DOCKER VOLUMES" "只有确认这些数据都可以丢，才建议继续。"; then
      run_cmd docker system prune -a --volumes -f
    else
      muted "确认文字不匹配，跳过 Docker volumes。"
    fi
  else
    muted "跳过 Docker volumes。"
  fi

  # 显示清理后的占用情况
  run_cmd docker system df
}

#===============================================================================
# scan_and_clean_node_modules — 递归扫描并清理 node_modules 目录
#===============================================================================
# 在用户指定的项目目录中递归查找所有 node_modules 目录。
# 由于 node_modules 体积庞大且可通过包管理器重新安装，删除它们
# 是释放空间的高效手段。但删除后需要重新 install，请注意。
# 用户可自定义扫描路径，默认扫描 ~/Code ~/Projects ~/Developer ~/Workspace 和当前目录。
scan_and_clean_node_modules() {
  section "扫描 node_modules"

  local input token root found_path count delete_mode
  local -a roots found
  local -A seen_roots seen_found

  # 让用户指定扫描目录，使用空格分隔
  if ! read "input?扫描哪些目录？用空格分隔 [~/Code ~/Projects ~/Developer ~/Workspace 当前目录] " </dev/tty; then
    print ""
    warn "未读取到输入，已取消扫描。"
    return 1
  fi
  input="${input:-~/Code ~/Projects ~/Developer ~/Workspace $PWD}"

  # ${(z)input} 按 shell 分词规则拆分输入，支持带引号的路径
  for token in ${(z)input}; do
    root="$(expand_user_path "$token")"
    if [[ -d "$root" ]]; then
      root="${root:A}"
      if [[ -z "${seen_roots[$root]-}" ]]; then
        roots+=("$root")
        seen_roots[$root]=1
      fi
    fi
  done

  if (( ${#roots[@]} == 0 )); then
    warn "没有可扫描的目录。"
    return 0
  fi

  info "开始扫描，目录较多时可能需要一会儿。"
  # 在每个根目录中查找 node_modules，-prune 避免递归进入已找到的 node_modules
  for root in "${roots[@]}"; do
    muted "扫描：$root"
    while IFS= read -r found_path; do
      found_path="${found_path:A}"
      if [[ -z "${seen_found[$found_path]-}" ]]; then
        found+=("$found_path")
        seen_found[$found_path]=1
      fi
    done < <(find "$root" -name node_modules -type d -prune -print 2>/dev/null)
  done

  if (( ${#found[@]} == 0 )); then
    ok "没有找到 node_modules。"
    return 0
  fi

  # 列出前 40 个 node_modules 及其大小，避免输出过多
  warn "找到 ${#found[@]} 个 node_modules。前 40 个如下："
  count=0
  for found_path in "${found[@]}"; do
    count=$((count + 1))
    [[ $count -gt 40 ]] && { muted "... 还有更多未显示"; break; }
    du -sh "$found_path" 2>/dev/null | sed 's/^/  /'
  done

  warn "删除 node_modules 后，需要在项目里重新 npm install / pnpm install / yarn install。"
  muted "a) 删除全部（需要确认短语）"
  muted "s) 逐项选择"
  muted "q) 不删除"
  if ! read "delete_mode?请选择 [a/s/q，默认 q] " </dev/tty; then
    print ""
    warn "未读取到输入，已取消删除。"
    return 1
  fi

  case "${delete_mode:l}" in
    a)
      if ask_type_to_confirm "DELETE NODE_MODULES" "确认要删除本次扫描到的所有 node_modules？"; then
        for found_path in "${found[@]}"; do
          remove_path_noask "$found_path" "node_modules"
        done
      else
        muted "确认文字不匹配，已取消。"
      fi
      ;;
    s)
      for found_path in "${found[@]}"; do
        print_size "$found_path" "node_modules"
        if ask_yes "删除这个 node_modules？" "n"; then
          remove_path_noask "$found_path" "node_modules"
        fi
      done
      ;;
    *) muted "已跳过删除 node_modules。" ;;
  esac
}

#===============================================================================
# 5. clean_node — Node.js / 前端生态清理
#===============================================================================
# 支持 npm、pnpm、yarn 三种包管理器的缓存清理。
# 缓存验证/清理通常安全，强制清空缓存需谨慎（默认不执行）。
# 提供 node_modules 扫描作为可选的高风险清理项。
clean_node() {
  section "Node / 前端清理"

  # npm：验证缓存完整性（比直接清空更温和）
  if has_cmd npm; then
    if ask_yes "执行 npm cache verify？" "y"; then
      run_cmd npm cache verify
    fi
    # npm cache clean --force 是强制清空，默认不执行
    if ask_yes "强制清空 npm cache？通常不必做，除非缓存异常或特别占空间。" "n"; then
      run_cmd npm cache clean --force
    fi
  else
    muted "未找到 npm。"
  fi

  # pnpm：清理全局 store 中不再被任何项目引用的包
  if has_cmd pnpm; then
    if ask_yes "执行 pnpm store prune？" "y"; then
      run_cmd pnpm store prune
    fi
  else
    muted "未找到 pnpm。"
  fi

  # yarn：清理全局缓存目录
  if has_cmd yarn; then
    if ask_yes "执行 yarn cache clean？" "y"; then
      run_cmd yarn cache clean
    fi
  else
    muted "未找到 yarn。"
  fi

  # 可选：扫描并删除项目中的 node_modules（高风险）
  if ask_yes "扫描并选择性删除旧项目里的 node_modules？" "n"; then
    scan_and_clean_node_modules
  fi
}

#===============================================================================
# 6. clean_swift_ios_deps — Swift / iOS 依赖缓存清理
#===============================================================================
# 清理 Swift Package Manager、CocoaPods、Carthage 的缓存。
# 注意：SwiftPM `.build` 目录不在缓存路径中，而是在各项目的根目录下，
# 因此需要通过扫描功能查找。
clean_swift_ios_deps() {
  section "Swift / iOS 依赖缓存清理"

  # SwiftPM 全局缓存目录
  remove_path_interactive "$HOME/Library/Caches/org.swift.swiftpm" "SwiftPM cache" "y"
  remove_path_interactive "$HOME/Library/org.swift.swiftpm/cache" "SwiftPM repository cache" "y"

  # CocoaPods 缓存清理
  if has_cmd pod; then
    if ask_yes "执行 pod cache clean --all？" "n"; then
      run_cmd pod cache clean --all
    fi
  else
    muted "未找到 pod。"
  fi

  # CocoaPods 和 Carthage 的缓存目录
  remove_path_interactive "$HOME/Library/Caches/CocoaPods" "CocoaPods cache" "n"
  remove_path_interactive "$HOME/Library/Caches/org.carthage.CarthageKit" "Carthage cache" "n"

  # 扫描项目目录中的 .build 目录（SwiftPM 编译产物，可重新生成）
  if ask_yes "扫描并删除项目内的 .build 目录？" "n"; then
    scan_and_delete_named_dirs ".build" "SwiftPM .build"
  fi
}

#===============================================================================
# scan_and_delete_named_dirs — 通用目录扫描与删除函数
#===============================================================================
# 在用户指定的项目根目录中递归查找指定名称的目录（如 node_modules、.build 等），
# 列出其大小后要求用户输入确认短语来删除。
# 参数：
#   $1 - 要查找的目录名（如 "node_modules"、".build"）
#   $2 - 显示标签（如 "SwiftPM .build"）
scan_and_delete_named_dirs() {
  local dir_name="$1"
  local label="$2"
  local input token root found_path count delete_mode
  local -a roots found
  local -A seen_roots seen_found

  if ! read "input?扫描哪些目录？用空格分隔 [~/Code ~/Projects ~/Developer ~/Workspace 当前目录] " </dev/tty; then
    print ""
    warn "未读取到输入，已取消扫描。"
    return 1
  fi
  input="${input:-~/Code ~/Projects ~/Developer ~/Workspace $PWD}"

  for token in ${(z)input}; do
    root="$(expand_user_path "$token")"
    if [[ -d "$root" ]]; then
      root="${root:A}"
      if [[ -z "${seen_roots[$root]-}" ]]; then
        roots+=("$root")
        seen_roots[$root]=1
      fi
    fi
  done

  if (( ${#roots[@]} == 0 )); then
    warn "没有可扫描的目录。"
    return 0
  fi

  # 在指定的根目录中递归查找目标目录
  for root in "${roots[@]}"; do
    muted "扫描：$root"
    while IFS= read -r found_path; do
      found_path="${found_path:A}"
      if [[ -z "${seen_found[$found_path]-}" ]]; then
        found+=("$found_path")
        seen_found[$found_path]=1
      fi
    done < <(find "$root" -name "$dir_name" -type d -prune -print 2>/dev/null)
  done

  if (( ${#found[@]} == 0 )); then
    ok "没有找到 $label。"
    return 0
  fi

  # 显示前 40 个找到的目录及其大小
  warn "找到 ${#found[@]} 个 $label。前 40 个如下："
  count=0
  for found_path in "${found[@]}"; do
    count=$((count + 1))
    [[ $count -gt 40 ]] && { muted "... 还有更多未显示"; break; }
    du -sh "$found_path" 2>/dev/null | sed 's/^/  /'
  done

  muted "a) 删除全部（需要确认短语）"
  muted "s) 逐项选择"
  muted "q) 不删除"
  if ! read "delete_mode?请选择 [a/s/q，默认 q] " </dev/tty; then
    print ""
    warn "未读取到输入，已取消删除。"
    return 1
  fi

  case "${delete_mode:l}" in
    a)
      if ask_type_to_confirm "DELETE $dir_name" "确认要删除本次扫描到的所有 $label？"; then
        for found_path in "${found[@]}"; do
          remove_path_noask "$found_path" "$label"
        done
      else
        muted "确认文字不匹配，已取消。"
      fi
      ;;
    s)
      for found_path in "${found[@]}"; do
        print_size "$found_path" "$label"
        if ask_yes "删除这个 $label？" "n"; then
          remove_path_noask "$found_path" "$label"
        fi
      done
      ;;
    *) muted "已跳过删除 $label。" ;;
  esac
}

#===============================================================================
# 7. clean_python_ruby_java_android — Python/Ruby/Java/Android 清理
#===============================================================================
# 涵盖后端和移动端开发常用工具的缓存和依赖清理：
#   - pip/pip3 cache purge
#   - gem cleanup 及 gem cache 子目录清理
#   - Gradle caches（Android/JVM 项目）
#   - Maven local repository（~/.m2/repository，高风险）
#   - Android SDK 目录（仅显示大小，不自动删除）
clean_python_ruby_java_android() {
  section "Python / Ruby / Java / Android 清理"

  # Python：清理 pip 下载缓存
  # 优先使用 pip3，其次 pip
  if has_cmd pip3; then
    if ask_yes "执行 pip3 cache purge？" "y"; then
      run_cmd pip3 cache purge
    fi
  elif has_cmd pip; then
    if ask_yes "执行 pip cache purge？" "y"; then
      run_cmd pip cache purge
    fi
  else
    muted "未找到 pip。"
  fi

  # Ruby：清理旧版本 gem 和缓存
  if has_cmd gem; then
    if ask_yes "执行 gem cleanup？" "n"; then
      run_cmd gem cleanup
    fi

    # ~/.gem 是 Ruby gems 的用户安装目录
    if [[ -d "$HOME/.gem" ]]; then
      print_size "$HOME/.gem" "Ruby gems 用户目录"
      info "脚本只会清理 ~/.gem 下名为 cache 的子目录内容，不会删除已安装 gem。"
      if ask_yes "清理 Ruby gem cache 子目录？" "n"; then
        local gem_cache_dir
        while IFS= read -r gem_cache_dir; do
          remove_dir_contents_noask "$gem_cache_dir" "Ruby gem cache"
        done < <(find "$HOME/.gem" -type d -name cache -print 2>/dev/null)
      fi
    fi
  else
    muted "未找到 gem。"
  fi

  # Gradle caches：Android 和 JVM 项目的依赖缓存
  print_size "$HOME/.gradle/caches" "Gradle caches"
  warn "删除 Gradle caches 后，Android / JVM 项目会重新下载依赖。"
  if ask_yes "删除 ~/.gradle/caches？" "n"; then
    remove_path_noask "$HOME/.gradle/caches" "Gradle caches"
  fi

  # Maven local repository：Java 项目的本地依赖仓库
  # 注意：本地 mvn install 的私有包也会被删除
  print_size "$HOME/.m2/repository" "Maven local repository"
  warn "删除 Maven local repository 后，Java 项目会重新下载依赖；本地 install 的私有包也可能被删。"
  if ask_yes "需要删除 ~/.m2/repository 吗？" "n"; then
    # 高风险操作，需二次输入确认
    if ask_type_to_confirm "DELETE MAVEN REPO" "确认要删除 ~/.m2/repository？"; then
      remove_path_noask "$HOME/.m2/repository" "Maven local repository"
    else
      muted "确认文字不匹配，跳过 Maven local repository。"
    fi
  else
    muted "跳过 Maven local repository。"
  fi

  # Android：仅显示大小，不自动删除
  # Android SDK system-images 和 AVD 最好通过 Android Studio 管理
  print_size "$HOME/Library/Android" "Android 用户目录"
  print_size "$HOME/.android" "Android dotfiles"
  warn "Android SDK system-images / AVD 建议用 Android Studio 的 SDK Manager / Device Manager 删除。脚本不自动删除。"
}

#===============================================================================
# a. clean_messaging_apps — 微信 / Telegram 缓存清理
#===============================================================================
# 清理常见即时通讯应用的缓存文件，包括图片、视频、文件等缓存。
# 不会删除聊天记录数据库，只清理可重新下载的缓存文件。
# 支持 Mac App Store 版和官网下载版两种安装方式。
clean_messaging_apps() {
  section "微信 / Telegram 缓存清理"
  warn "请先退出微信和 Telegram，避免应用正在写入缓存。"
  warn "不会删除聊天数据库；但 MessageTemp/下载目录可能包含仅存本地的媒体，请仔细确认。"

  local found_wechat=0
  local found_telegram=0

  # ---- 微信（WeChat）----
  # 微信在 macOS 上有两种安装方式，路径不同
  local wechat_app_support="$HOME/Library/Containers/com.tencent.xinWeChat/Data/Library/Application Support/com.tencent.xinWeChat"
  local wechat_cache="$HOME/Library/Containers/com.tencent.xinWeChat/Data/Library/Caches"

  # 检查 Mac App Store 版本的微信
  if [[ -d "$wechat_app_support" ]]; then
    found_wechat=1
    info "检测到微信（App Store 版）"

    # 显示微信总占用
    print_size "$HOME/Library/Containers/com.tencent.xinWeChat" "微信总占用"
    print ""

    # 清理 Caches 目录
    if [[ -d "$wechat_cache" ]]; then
      print_size "$wechat_cache" "微信 Caches"
      if ask_yes "清理微信 Caches 目录内容？" "y"; then
        remove_dir_contents_noask "$wechat_cache" "微信 Caches"
      fi
    fi

    # 清理临时消息文件（图片、视频等）
    # MessageTemp 目录存放聊天中的图片、视频等临时文件
    local wechat_msg_temp
    while IFS= read -r wechat_msg_temp; do
      if [[ -d "$wechat_msg_temp" ]]; then
        print_size "$wechat_msg_temp" "微信临时消息文件"
        if ask_yes "清理此微信临时消息目录？" "n"; then
          remove_dir_contents_noask "$wechat_msg_temp" "微信临时消息文件"
        fi
      fi
    done < <(find "$wechat_app_support" -maxdepth 5 -type d -name "MessageTemp" 2>/dev/null)

    # 清理 Image 缓存目录（头像、缩略图等）
    local wechat_img_cache
    while IFS= read -r wechat_img_cache; do
      if [[ -d "$wechat_img_cache" ]]; then
        print_size "$wechat_img_cache" "微信图片缓存"
        if ask_yes "清理此微信图片缓存目录？" "n"; then
          remove_dir_contents_noask "$wechat_img_cache" "微信图片缓存"
        fi
      fi
    done < <(find "$wechat_app_support" -maxdepth 6 -type d \( -name "Image" -o -name "Img" -o -name "avatar" \) 2>/dev/null)
  fi

  # 检查官网下载版微信（非 App Store）
  local wechat_direct="$HOME/Library/Application Support/com.tencent.xinWeChat"
  if [[ -d "$wechat_direct" ]]; then
    found_wechat=1
    info "检测到微信（官网版）"
    print_size "$wechat_direct" "微信数据目录"
    # 官网版的缓存路径类似，但可能有所不同
    local wechat_direct_cache="$HOME/Library/Caches/com.tencent.xinWeChat"
    if [[ -d "$wechat_direct_cache" ]]; then
      print_size "$wechat_direct_cache" "微信 Caches"
      if ask_yes "清理微信 Caches？" "y"; then
        remove_dir_contents_noask "$wechat_direct_cache" "微信 Caches"
      fi
    fi
  fi

  if (( ! found_wechat )); then
    muted "未检测到微信安装。"
  fi

  print ""

  # ---- Telegram ----
  # Telegram 同样有两种安装方式
  local tg_app_support="$HOME/Library/Containers/org.telegram.desktop/Data/Library/Application Support/Telegram Desktop"
  local tg_cache="$HOME/Library/Containers/org.telegram.desktop/Data/Library/Caches"
  local tg_direct="$HOME/Library/Application Support/Telegram Desktop"
  local tg_direct_cache="$HOME/Library/Caches/Telegram Desktop"

  # 检查 App Store 版
  if [[ -d "$tg_app_support" ]]; then
    found_telegram=1
    info "检测到 Telegram（App Store 版）"

    print_size "$HOME/Library/Containers/org.telegram.desktop" "Telegram 总占用"
    print ""

    if [[ -d "$tg_cache" ]]; then
      print_size "$tg_cache" "Telegram Caches"
      if ask_yes "清理 Telegram Caches 目录内容？" "y"; then
        remove_dir_contents_noask "$tg_cache" "Telegram Caches"
      fi
    fi

    # Telegram 的临时下载文件
    local tg_downloads="$tg_app_support/downloads"
    if [[ -d "$tg_downloads" ]]; then
      print_size "$tg_downloads" "Telegram 下载文件"
      if ask_yes "清理 Telegram 下载文件目录？" "n"; then
        remove_dir_contents_noask "$tg_downloads" "Telegram 下载文件"
      fi
    fi
  fi

  # 检查官网版 Telegram
  if [[ -d "$tg_direct" ]]; then
    found_telegram=1
    info "检测到 Telegram（官网版）"
    print_size "$tg_direct" "Telegram 数据目录"

    if [[ -d "$tg_direct_cache" ]]; then
      print_size "$tg_direct_cache" "Telegram Caches"
      if ask_yes "清理 Telegram Caches？" "y"; then
        remove_dir_contents_noask "$tg_direct_cache" "Telegram Caches"
      fi
    fi
  fi

  # 也检查 Group Containers 中的 Telegram 共享数据
  local tg_group
  local tg_group_found=0
  for tg_group in "$HOME/Library/Group Containers"/*.telegram*/; do
    if [[ -d "$tg_group" ]]; then
      tg_group_found=1
      print_size "$tg_group" "Telegram Group Container"
      # Group Container 中的缓存
      local tg_group_cache="$tg_group/Library/Caches"
      if [[ -d "$tg_group_cache" ]]; then
        if ask_yes "清理 Telegram Group Container 缓存？" "n"; then
          remove_dir_contents_noask "$tg_group_cache" "Telegram Group 缓存"
        fi
      fi
    fi
  done

  if (( ! found_telegram && ! tg_group_found )); then
    muted "未检测到 Telegram 安装。"
  fi

  if (( ! found_wechat && ! found_telegram && ! tg_group_found )); then
    warn "未检测到微信或 Telegram。"
  fi
}

#===============================================================================
# 8. clean_go_rust_flutter — Go / Rust / Flutter 缓存清理
#===============================================================================
# 清理 Go module cache、build cache、Cargo registry、Dart/Flutter pub cache、
# Conda 包缓存等语言生态的依赖和编译缓存。
# 这些缓存均可通过各自的包管理器重新下载或重建。
clean_go_rust_flutter() {
  section "Go / Rust / Flutter 缓存清理"

  local found_any=0

  # ---- Go ----
  # Go module cache：下载的模块源码和编译缓存
  # 优先读取 go env，以支持自定义 GOMODCACHE / GOCACHE。
  local go_mod_cache go_build_cache
  if has_cmd go; then
    go_mod_cache="$(go env GOMODCACHE 2>/dev/null)"
    go_build_cache="$(go env GOCACHE 2>/dev/null)"
  fi
  [[ -z "$go_mod_cache" ]] && go_mod_cache="${${GOPATH:-$HOME/go}%%:*}/pkg/mod"
  [[ -z "$go_build_cache" ]] && go_build_cache="$HOME/Library/Caches/go-build"

  if [[ -d "$go_mod_cache" ]]; then
    found_any=1
    print_size "$go_mod_cache" "Go module cache"
    info "Go module cache 存储下载的模块源码。删除后下次 go build 会重新下载。"
    if ask_yes "清理 Go module cache？" "n"; then
      remove_dir_contents_noask "$go_mod_cache" "Go module cache"
    fi
  fi

  # Go build cache：编译产物缓存
  if [[ -d "$go_build_cache" ]]; then
    found_any=1
    print_size "$go_build_cache" "Go build cache"
    if ask_yes "清理 Go build cache？下次编译会稍慢。" "y"; then
      remove_dir_contents_noask "$go_build_cache" "Go build cache"
    fi
  fi

  # 也尝试用 go 命令清理
  if has_cmd go; then
    if ask_yes "执行 go clean -cache -modcache？清理所有 Go 缓存。" "n"; then
      if guard_path "$go_build_cache" && guard_path "$go_mod_cache"; then
        run_cmd go clean -cache -modcache
      else
        warn "Go 缓存路径未通过安全检查，已跳过 go clean。"
      fi
    fi
  fi

  # ---- Rust / Cargo ----
  local cargo_reg="$HOME/.cargo/registry"
  if [[ -d "$cargo_reg" ]]; then
    found_any=1
    print_size "$cargo_reg" "Cargo registry cache"
    info "Cargo registry cache 存储 crate 索引和下载的包。cargo build 时会自动重新下载。"
    if ask_yes "清理 Cargo registry cache？" "n"; then
      remove_dir_contents_noask "$cargo_reg" "Cargo registry cache"
    fi
  fi

  local cargo_git="$HOME/.cargo/git"
  if [[ -d "$cargo_git" ]]; then
    found_any=1
    print_size "$cargo_git" "Cargo git checkouts"
    if ask_yes "清理 Cargo git checkouts？" "n"; then
      remove_dir_contents_noask "$cargo_git" "Cargo git checkouts"
    fi
  fi

  # ---- Dart / Flutter ----
  # pub cache 位置由 PUB_CACHE 环境变量决定，未设置时默认为 ~/.pub-cache。
  # `flutter pub cache list` 输出的是包列表而非缓存路径，不应用来探测目录。
  local pub_cache="${PUB_CACHE:-$HOME/.pub-cache}"
  pub_cache="${pub_cache:A}"

  if [[ -d "$pub_cache" ]]; then
    found_any=1
    print_size "$pub_cache" "Dart/Flutter pub cache"
    info "pub cache 存储 Dart/Flutter 包。flutter pub get / dart pub get 可恢复。"
    if ! guard_path "$pub_cache"; then
      warn "pub cache 路径未通过安全检查，已跳过。"
    else
      local -a pub_tool
      local flutter_command bundled_dart
      if has_cmd dart; then
        pub_tool=(dart pub)
      elif has_cmd flutter; then
        flutter_command="$(command -v flutter)"
        bundled_dart="${flutter_command:A:h}/cache/dart-sdk/bin/dart"
        if [[ -x "$bundled_dart" ]]; then
          pub_tool=("$bundled_dart" pub)
        else
          pub_tool=(flutter pub)
        fi
      fi

      # 较新的 Dart SDK 支持 cache gc，只删除未被现有项目引用的包，比全量 clean 更保守。
      # dart 命令的能力检测很快；不用 flutter 做探测，避免触发 SDK 检查/更新而久等。
      if (( ${#pub_tool[@]} > 0 )) && [[ "${pub_tool[1]:t}" == "dart" ]] && "${pub_tool[@]}" cache gc --help >/dev/null 2>&1; then
        if ask_yes "清理未被项目引用的 pub 包？（推荐）" "y"; then
          run_cmd "${pub_tool[@]}" cache gc
        fi
      fi

      if ask_yes "彻底清空 pub cache？所有包都需要重新下载。" "n"; then
        if (( ${#pub_tool[@]} > 0 )); then
          run_cmd "${pub_tool[@]}" cache clean
        else
          remove_dir_contents_noask "$pub_cache" "pub cache"
        fi
      fi
    fi
  fi

  # ---- Conda / Miniconda / Anaconda ----
  if has_cmd conda; then
    found_any=1
    print ""
    info "Conda 清理选项："
    muted "  conda clean --packages   - 删除未使用的包缓存"
    muted "  conda clean --tarballs   - 删除下载的 tarball"
    muted "  conda clean --index-cache - 删除索引缓存"
    if ask_yes "执行 conda clean --all？清理以上所有。" "n"; then
      run_cmd conda clean --all -y
    fi
  fi

  # 手动检查常见 conda 路径（即使 conda 命令不可用）
  local pkg_dir
  local -a conda_pkg_dirs
  conda_pkg_dirs=(
    "$HOME/miniconda3/pkgs"
    "$HOME/anaconda3/pkgs"
    "$HOME/miniforge3/pkgs"
    "$HOME/mambaforge/pkgs"
    "$HOME/opt/miniconda3/pkgs"
  )
  for pkg_dir in "${conda_pkg_dirs[@]}"; do
    if [[ -d "$pkg_dir" ]]; then
      found_any=1
      print_size "$pkg_dir" "Conda 包缓存"
      info "这些是 conda 下载的包文件。清理后仍可 conda install 重新下载。"
      if ask_yes "清理此 conda 包缓存目录？" "n"; then
        remove_dir_contents_noask "$pkg_dir" "Conda 包缓存"
      fi
    fi
  done

  if (( ! found_any )); then
    muted "未检测到 Go / Rust / Flutter / Conda 缓存。"
  fi
}

#===============================================================================
# 9. clean_editor_ide_caches — 编辑器 & IDE 缓存清理
#===============================================================================
# 清理 VS Code、JetBrains IDE、Xcode 附属缓存等编辑器/IDE 的缓存文件。
# 这些缓存通常可重建，但应先退出相关编辑器。
clean_editor_ide_caches() {
  section "编辑器 & IDE 缓存清理"

  local found_any=0
  warn "建议先退出要清理的编辑器/IDE，避免它们正在写入缓存。"

  # ---- VS Code ----
  local vscode_base="$HOME/Library/Application Support/Code"
  if [[ -d "$vscode_base" ]]; then
    found_any=1
    info "检测到 VS Code"

    # CachedData：编辑器缓存数据
    remove_dir_contents_interactive "$vscode_base/CachedData" "VS Code CachedData" "y"
    # Cache：运行时缓存
    remove_dir_contents_interactive "$vscode_base/Cache" "VS Code Cache" "y"
    # CachedExtensions：扩展缓存
    remove_dir_contents_interactive "$vscode_base/CachedExtensions" "VS Code CachedExtensions" "y"
    # CachedExtensionVSIXs：扩展安装包缓存
    remove_dir_contents_interactive "$vscode_base/CachedExtensionVSIXs" "VS Code 扩展安装包缓存" "y"
  else
    muted "未检测到 VS Code。"
  fi

  # Code - Insiders 和 Cursor 需要独立检测，它们并不依赖普通版 VS Code。
  local vscode_insiders="$HOME/Library/Application Support/Code - Insiders"
  if [[ -d "$vscode_insiders" ]]; then
    found_any=1
    info "检测到 VS Code Insiders"
    remove_dir_contents_interactive "$vscode_insiders/CachedData" "VS Code Insiders CachedData" "y"
    remove_dir_contents_interactive "$vscode_insiders/Cache" "VS Code Insiders Cache" "y"
    remove_dir_contents_interactive "$vscode_insiders/CachedExtensions" "VS Code Insiders CachedExtensions" "y"
    remove_dir_contents_interactive "$vscode_insiders/CachedExtensionVSIXs" "VS Code Insiders 扩展安装包缓存" "y"
  fi

  local cursor_base="$HOME/Library/Application Support/Cursor"
  if [[ -d "$cursor_base" ]]; then
    found_any=1
    info "检测到 Cursor"
    remove_dir_contents_interactive "$cursor_base/CachedData" "Cursor CachedData" "y"
    remove_dir_contents_interactive "$cursor_base/Cache" "Cursor Cache" "y"
    remove_dir_contents_interactive "$cursor_base/CachedExtensions" "Cursor CachedExtensions" "y"
  fi

  # ---- JetBrains IDE ----
  local jb_caches="$HOME/Library/Caches/JetBrains"
  if [[ -d "$jb_caches" ]]; then
    found_any=1
    print ""
    info "检测到 JetBrains IDE 缓存目录"
    print_size "$jb_caches" "JetBrains 缓存总目录"

    # 列出各 IDE 的缓存子目录（(N) 防止空 glob 产生字面量字符串）
    local jb_sub
    for jb_sub in "$jb_caches"/*(/N); do
      local jb_name="${jb_sub:t}"
      print_size "$jb_sub" "  $jb_name"
    done

    warn "JetBrains IDE 缓存包括索引、编译缓存等。删除后 IDE 需要重建索引，首次启动会变慢。"
    if ask_yes "清理 JetBrains IDE 缓存？不会影响项目配置和许可证。" "n"; then
      if ask_type_to_confirm "DELETE JETBRAINS CACHES" "确认要清理所有 JetBrains IDE 缓存？"; then
        remove_dir_contents_noask "$jb_caches" "JetBrains 缓存"
      else
        muted "确认文字不匹配，跳过 JetBrains 缓存。"
      fi
    else
      muted "跳过 JetBrains 缓存。"
    fi
  else
    muted "未检测到 JetBrains IDE 缓存。"
  fi

  # ---- Xcode 附加缓存 ----
  print ""

  # iOS DeviceSupport：真机调试符号文件
  # 每个 iOS 版本约 2-5GB，旧版本可安全删除
  local ios_ds="$HOME/Library/Developer/Xcode/iOS DeviceSupport"
  if [[ -d "$ios_ds" ]]; then
    found_any=1
    print_size "$ios_ds" "iOS DeviceSupport（真机调试符号）"
    info "每个 iOS 版本的符号文件约 2-5GB。Xcode 重连设备时会自动下载当前版本符号。"
    info "旧 iOS 版本的符号文件通常可以安全删除。"

    # 列出各版本（(N) 防止空 glob 产生字面量字符串）
    local ds_ver
    for ds_ver in "$ios_ds"/*(/N); do
      local ver_name="${ds_ver:t}"
      print_size "$ds_ver" "  iOS $ver_name"
    done

    if ask_yes "清理 iOS DeviceSupport？可以选择性删除旧版本。" "n"; then
      # 让用户选择：删除所有还是选择性
      print ""
      muted "a) 删除所有 iOS DeviceSupport"
      muted "b) 只删除旧版本（保留最近 2 个版本）"
      muted "c) 跳过"
      local ds_choice
      if ! read "ds_choice?请选择 [a/b/c，默认 c] " </dev/tty; then
        print ""
        warn "未读取到输入，已跳过 iOS DeviceSupport。"
        ds_choice="c"
      fi
      case "${ds_choice:l}" in
        a)
          remove_dir_contents_noask "$ios_ds" "iOS DeviceSupport（全部）"
          ;;
        b)
          # 按名称排序，保留最近 2 个版本（(N) 防止空 glob 产生字面量字符串）
          local -a versions
          local v
          for v in "$ios_ds"/*(/N); do
            versions+=("${v:t}")
          done
          # 按版本号排序（简单字符串排序，数字版本号效果尚可）
          local sorted_versions
          sorted_versions=(${(On)versions})
          local keep_count=2
          local skip=0
          for v in "${sorted_versions[@]}"; do
            if (( skip < keep_count )); then
              muted "保留：iOS $v"
              skip=$((skip + 1))
            else
              local del_path="$ios_ds/$v"
              print_size "$del_path" "删除 iOS $v"
              if ask_yes "确认删除 iOS $v DeviceSupport？" "y"; then
                remove_path_noask "$del_path" "iOS $v DeviceSupport"
              fi
            fi
          done
          ;;
        *)
          muted "跳过 iOS DeviceSupport。"
          ;;
      esac
    fi
  fi

  # Xcode Previews 缓存
  local xcode_previews="$HOME/Library/Developer/Xcode/UserData/Previews"
  if [[ -d "$xcode_previews" ]]; then
    found_any=1
    print_size "$xcode_previews" "Xcode Previews 缓存"
    if ask_yes "清理 Xcode Previews 缓存？" "y"; then
      remove_dir_contents_noask "$xcode_previews" "Xcode Previews 缓存"
    fi
  fi

  if (( ! found_any )); then
    muted "未检测到常见编辑器/IDE 缓存。"
  fi
}

#===============================================================================
# 0. clean_system_caches_logs — 系统缓存 & 日志清理
#===============================================================================
# 清理 macOS 用户空间缓存、应用日志、浏览器缓存、Quick Look 缓存等。
# 这些缓存均可安全删除，系统和应用会自动重建。
# 同时显示 iOS 备份等大目录供用户手动处理。
clean_system_caches_logs() {
  section "系统缓存 & 日志清理"
  info "清理用户缓存、应用日志、浏览器缓存等。均为可安全重建的数据。"
  warn "个人数据（如 iOS 备份、Mail 下载）只会显示大小，不会自动删除。"

  # ---- ~/Library/Caches 智能清理 ----
  local caches_dir="$HOME/Library/Caches"
  if [[ -d "$caches_dir" ]]; then
    print_size "$caches_dir" "用户 Caches 总目录"
    print ""
    info "以下是 ~/Library/Caches 中占用较大的子目录（前 20 个）："

    # 列出占用最大的子目录
    local -a cache_items
    local cache_line cache_size cache_path
    while IFS=$'\t' read -r cache_size cache_path; do
      cache_items+=("$cache_size|$cache_path")
    done < <(du -sh "$caches_dir"/*(/N) 2>/dev/null | sort -hr | head -20)

    if (( ${#cache_items[@]} > 0 )); then
      local idx=1
      for cache_line in "${cache_items[@]}"; do
        cache_size="${cache_line%%|*}"
        cache_path="${cache_line##*|}"
        muted "  $idx) $cache_size  ${cache_path:t}"
        idx=$((idx + 1))
      done
    fi

    print ""
    warn "以上缓存均可安全删除。应用下次启动时会自动重建。"
    warn "建议保留当前正在使用的应用的缓存，避免影响工作。"

    if ask_yes "清理 ~/Library/Caches 全部内容？" "n"; then
      if ask_type_to_confirm "CLEAR CACHES" "确认要清空 ~/Library/Caches 全部内容？应用重启后缓存会自动重建。"; then
        remove_dir_contents_noask "$caches_dir" "用户 Caches"
      else
        muted "确认文字不匹配，跳过 Caches 清理。"
      fi
    else
      muted "跳过 Caches 清理。"
    fi
  fi

  # ---- 日志文件 ----
  print ""
  local logs_dir="$HOME/Library/Logs"
  if [[ -d "$logs_dir" ]]; then
    print_size "$logs_dir" "用户 Logs 目录"
    info "包括应用日志、DiagnosticReports（crash 报告）、spin dump 等。"
    info "这些是纯诊断文件，删除不影响任何应用功能。"

    if ask_yes "清理 ~/Library/Logs 内容？" "n"; then
      warn "会跳过本脚本自身的日志文件 ($(basename "$LOG_FILE"))，以免丢失本次运行记录。"
      # 先删除其他日志，再保留本脚本日志
      if guard_path "$logs_dir"; then
        run_cmd find "$logs_dir" -mindepth 1 -maxdepth 1 \( -name 'mac-dev-clean-*.log' -prune \) -o -exec rm -rf -- {} +
      fi
      warn "脚本自身的日志和所有 mac-dev-clean 历史日志均保留。如需清理请手动删除 ~/Library/Logs/mac-dev-clean-*.log"
    else
      muted "跳过 Logs 清理。"
    fi
  fi

  # ---- Quick Look 缩略图缓存 ----
  print ""
  local ql_cache
  # Quick Look 缓存位置因 macOS 版本而异，尝试多个可能路径
  local -a ql_paths
  local darwin_cache_dir
  darwin_cache_dir="$(getconf DARWIN_USER_CACHE_DIR 2>/dev/null)"
  ql_paths=(
    "${darwin_cache_dir}com.apple.QuickLook.thumbnailcache"
    "$HOME/Library/Caches/com.apple.QuickLook.thumbnailcache"
    "${TMPDIR%/}/../C/com.apple.QuickLook.thumbnailcache"
  )
  local ql_found=0
  for ql_cache in "${ql_paths[@]}"; do
    if [[ -d "$ql_cache" ]]; then
      ql_found=1
      print_size "$ql_cache" "Quick Look 缩略图缓存"
      if ask_yes "清理 Quick Look 缩略图缓存？系统会自动重建。" "y"; then
        remove_dir_contents_noask "$ql_cache" "Quick Look 缓存"
      fi
      break
    fi
  done
  (( ! ql_found )) && muted "未检测到 Quick Look 缓存目录。"

  # ---- 字体缓存 ----
  local font_cache="$HOME/Library/Caches/com.apple.FontRegistry"
  if [[ -d "$font_cache" ]]; then
    print_size "$font_cache" "字体注册缓存"
    if ask_yes "清理字体注册缓存？重启后自动重建。" "n"; then
      remove_dir_contents_noask "$font_cache" "字体缓存"
    fi
  fi

  # ---- 浏览器缓存 ----
  print ""
  muted "--- 浏览器缓存 ---"

  # Chrome
  local chrome_cache="$HOME/Library/Caches/Google/Chrome"
  if [[ -d "$chrome_cache" ]]; then
    print_size "$chrome_cache" "Chrome 缓存"
    info "只清理缓存，不删除 Cookie、书签或密码。建议先退出 Chrome。"
    if ask_yes "清理 Chrome 缓存？" "n"; then
      remove_dir_contents_noask "$chrome_cache" "Chrome 缓存"
    fi
  else
    muted "未检测到 Chrome 缓存。"
  fi

  # Safari
  local safari_cache="$HOME/Library/Caches/com.apple.Safari"
  if [[ -d "$safari_cache" ]]; then
    print_size "$safari_cache" "Safari 缓存"
    if ask_yes "清理 Safari 缓存？" "n"; then
      remove_dir_contents_noask "$safari_cache" "Safari 缓存"
    fi
  else
    muted "未检测到 Safari 缓存。"
  fi

  # Firefox
  local ff_cache
  local ff_profiles="$HOME/Library/Application Support/Firefox/Profiles"
  if [[ -d "$ff_profiles" ]]; then
    local ff_found=0
    while IFS= read -r ff_cache; do
      if [[ -d "$ff_cache" ]]; then
        ff_found=1
        print_size "$ff_cache" "Firefox 缓存"
        if ask_yes "清理此 Firefox 缓存？" "n"; then
          remove_dir_contents_noask "$ff_cache" "Firefox 缓存"
        fi
      fi
    done < <(find "$ff_profiles" -maxdepth 3 -type d -name cache2 2>/dev/null)
    (( ! ff_found )) && muted "未检测到 Firefox 缓存目录。"
  else
    muted "未检测到 Firefox。"
  fi

  # ---- iOS 备份（仅显示，不自动删除）----
  print ""
  muted "--- iOS 设备备份 ---"
  local ios_backup="$HOME/Library/Application Support/MobileSync/Backup"
  if [[ -d "$ios_backup" ]]; then
    print_size "$ios_backup" "iOS 设备备份"
    warn "iOS 备份可能包含重要数据（照片、聊天记录、App 数据等）。"
    warn "脚本不会自动删除 iOS 备份。"
    info "如需管理备份，可在 Finder 中：连接 iPhone → 通用 → 管理备份。"
    if has_cmd open && ask_yes "在 Finder 中打开 iOS 备份目录？" "n"; then
      run_cmd open "$ios_backup"
    fi
  else
    muted "未检测到 iOS 备份。"
  fi

  # ---- Mail 下载附件 ----
  local mail_dl="$HOME/Library/Containers/com.apple.mail/Data/Library/Mail Downloads"
  if [[ -d "$mail_dl" ]]; then
    print_size "$mail_dl" "Mail 下载附件"
    info "Mail 中查看过的附件会缓存在此。删除不影响邮件本身，重新查看时会重新下载。"
    if ask_yes "清理 Mail 下载附件？" "n"; then
      remove_dir_contents_noask "$mail_dl" "Mail 下载附件"
    fi
  fi
}

#===============================================================================
# b. scan_space_usage — 扫描常见空间占用
#===============================================================================
# 纯诊断功能：遍历常见的大目录，显示各自占用的磁盘空间。
# 不执行任何删除操作，仅帮助用户了解空间分布。
scan_space_usage() {
  section "常见占用扫描"
  show_disk_space

  print ""
  # 用户目录中的常见大项
  print_size "$HOME/Downloads" "Downloads"
  print_size "$HOME/Movies" "Movies"
  print_size "$HOME/Library/Caches" "用户 Caches"
  print_size "$HOME/Library/Application Support" "Application Support"
  print_size "$HOME/Library/Containers" "Containers"
  # 开发工具相关目录
  print_size "$HOME/Library/Developer/Xcode" "Xcode"
  print_size "$HOME/Library/Developer/CoreSimulator" "CoreSimulator"
  print_size "$HOME/Library/Developer/Xcode/Archives" "Xcode Archives"
  print_size "$HOME/Library/Developer/Xcode/iOS DeviceSupport" "iOS DeviceSupport"
  print_size "$HOME/.gradle" "Gradle"
  print_size "$HOME/.m2" "Maven"
  print_size "$HOME/Library/Android" "Android"

  # 包管理器 / 语言生态
  print ""
  muted "--- 语言生态 ---"
  local scan_go_mod_cache scan_go_build_cache scan_pub_cache
  if has_cmd go; then
    scan_go_mod_cache="$(go env GOMODCACHE 2>/dev/null)"
    scan_go_build_cache="$(go env GOCACHE 2>/dev/null)"
  fi
  [[ -z "$scan_go_mod_cache" ]] && scan_go_mod_cache="${${GOPATH:-$HOME/go}%%:*}/pkg/mod"
  [[ -z "$scan_go_build_cache" ]] && scan_go_build_cache="$HOME/Library/Caches/go-build"
  scan_pub_cache="${PUB_CACHE:-$HOME/.pub-cache}"

  print_size "$scan_go_mod_cache" "Go module cache"
  print_size "$scan_go_build_cache" "Go build cache"
  print_size "$HOME/.cargo/registry" "Cargo registry"
  print_size "$HOME/.cargo/git" "Cargo git checkouts"
  print_size "$scan_pub_cache" "Dart/Flutter pub cache"
  local conda_dir
  local -a conda_dirs=("$HOME/miniconda3/pkgs" "$HOME/anaconda3/pkgs" "$HOME/miniforge3/pkgs")
  for conda_dir in "${conda_dirs[@]}"; do
    [[ -d "$conda_dir" ]] && print_size "$conda_dir" "Conda 包缓存"
  done

  # 编辑器 / IDE
  print ""
  muted "--- 编辑器 & IDE ---"
  [[ -d "$HOME/Library/Application Support/Code" ]] && print_size "$HOME/Library/Application Support/Code" "VS Code"
  [[ -d "$HOME/Library/Caches/JetBrains" ]] && print_size "$HOME/Library/Caches/JetBrains" "JetBrains 缓存"

  # 即时通讯应用
  print ""
  muted "--- 即时通讯 ---"
  [[ -d "$HOME/Library/Containers/com.tencent.xinWeChat" ]] && print_size "$HOME/Library/Containers/com.tencent.xinWeChat" "微信 (App Store)"
  [[ -d "$HOME/Library/Application Support/com.tencent.xinWeChat" ]] && print_size "$HOME/Library/Application Support/com.tencent.xinWeChat" "微信 (官网版)"
  [[ -d "$HOME/Library/Containers/org.telegram.desktop" ]] && print_size "$HOME/Library/Containers/org.telegram.desktop" "Telegram (App Store)"
  [[ -d "$HOME/Library/Application Support/Telegram Desktop" ]] && print_size "$HOME/Library/Application Support/Telegram Desktop" "Telegram (官网版)"

  # 系统
  print ""
  muted "--- 系统 ---"
  print_size "$HOME/Library/Logs" "用户 Logs"
  [[ -d "$HOME/Library/Application Support/MobileSync/Backup" ]] && print_size "$HOME/Library/Application Support/MobileSync/Backup" "iOS 备份"

  # Homebrew 缓存
  if has_cmd brew; then
    local cache_path
    cache_path="$(brew --cache 2>/dev/null)"
    [[ -n "$cache_path" ]] && print_size "$cache_path" "Homebrew cache"
  fi

  # Docker 磁盘占用
  if has_cmd docker; then
    print ""
    info "Docker 占用："
    run_cmd docker system df
  fi
}

#===============================================================================
# c. open_manual_cleanup_locations — 手动检查高风险目录
#===============================================================================
# 这些目录可能包含重要的个人数据，脚本不会自动删除它们。
# 此函数仅帮助用户用 Finder 打开这些位置，让用户自行判断和清理。
open_manual_cleanup_locations() {
  section "手动检查位置"
  warn "这些目录可能包含重要数据。脚本只帮你打开 Finder，不自动删除。"

  local item_path
  local -a paths
  paths=(
    "$HOME/Downloads"                          # 下载目录
    "$HOME/Movies"                              # 影片目录（可能包含录屏）
    "$HOME/Library/Application Support"         # 应用支持文件
    "$HOME/Library/Containers"                  # 沙盒应用容器
    "$HOME/Library/Developer/Xcode/Archives"    # Xcode 归档
  )

  # 列出存在的目录路径
  for item_path in "${paths[@]}"; do
    [[ -e "$item_path" ]] && muted "$item_path"
  done

  # 可选：用 Finder 打开这些目录
  if has_cmd open && ask_yes "在 Finder 中打开这些目录？" "n"; then
    for item_path in "${paths[@]}"; do
      [[ -e "$item_path" ]] && run_cmd open "$item_path"
    done
  fi
}

#===============================================================================
# d. regular_cleanup_bundle — 全部常规清理套餐
#===============================================================================
# 先执行一次快速安全清理，再进入不重复的语言、IDE、系统和通讯缓存模块。
# Homebrew、Node 和 SwiftPM 的基础清理已包含在快速清理中，不再重复执行。
regular_cleanup_bundle() {
  section "全部常规清理"
  info "会依次执行快速清理、语言缓存、IDE缓存、系统缓存和通讯缓存。"
  info "重复项只执行一次；高风险项仍会单独确认。"

  if ! ask_yes "继续？" "y"; then
    return 0
  fi

  # 跳过快速清理自己的第二次总确认，因为用户已在上方确认。
  safe_quick_cleanup 1
  clean_python_ruby_java_android
  clean_go_rust_flutter
  clean_editor_ide_caches
  clean_system_caches_logs
  clean_messaging_apps

  # Docker 清理是可选的高风险项
  if has_cmd docker && ask_yes "进入 Docker 清理菜单？" "n"; then
    clean_docker
  fi
}

#===============================================================================
# UI 函数：标题和菜单
#===============================================================================

# show_header — 显示脚本标题栏
# 包含应用名称、版本、日志路径和 dry-run 状态
show_header() {
  # TERM=dumb、输出重定向或用户设置 NO_CLEAR=1 时不清屏。
  if [[ -t 1 && "${TERM:-dumb}" != "dumb" && "${NO_CLEAR:-0}" != "1" ]]; then
    clear 2>/dev/null
  fi
  print -r -- "${BOLD}${APP_NAME} ${VERSION}${RESET}"
  print -r -- "面向 macOS 开发者的保守清理脚本"
  print -r -- "日志：$LOG_FILE"
  if (( DRY_RUN )); then
    warn "当前是 dry-run 模式：只预览，不删除。"
  fi
  line
}

# show_menu — 显示交互式菜单
# 用户输入对应数字/字母选择要执行的操作
show_menu() {
  print ""
  print -r -- "请选择："
  print -r -- "  1) 快速安全清理（推荐）"
  print -r -- "  2) Xcode / Simulator 清理"
  print -r -- "  3) Homebrew 清理"
  print -r -- "  4) Docker 清理"
  print -r -- "  5) Node / 前端清理"
  print -r -- "  6) Swift / iOS 依赖缓存清理"
  print -r -- "  7) Python / Ruby / Java / Android 清理"
  print -r -- "  8) Go / Rust / Flutter 清理"
  print -r -- "  9) 编辑器 & IDE 缓存清理"
  print -r -- "  0) 系统缓存 & 日志清理"
  print -r -- "  a) 微信 / Telegram 缓存清理"
  print -r -- "  b) 扫描常见空间占用"
  print -r -- "  c) 打开高风险目录，手动检查"
  print -r -- "  d) 全部常规清理"
  print -r -- "  e) 切换 dry-run 模式"
  print -r -- "  q) 退出"
  print ""
}

#===============================================================================
# 命令行参数解析
#===============================================================================

# parse_args — 解析脚本的命令行参数
# 支持的参数：
#   --dry-run, -n   启用预览模式（只打印命令，不执行删除）
#   --help, -h      显示帮助信息并退出
show_help() {
  print -r -- "用法：./mac-dev-clean.zsh [选项]"
  print -r -- ""
  print -r -- "选项："
  print -r -- "  --dry-run, -n  只预览命令，不执行任何修改"
  print -r -- "  --help, -h     显示帮助"
  print -r -- "  --version, -v  显示版本"
  print -r -- ""
  print -r -- "建议首次运行：./mac-dev-clean.zsh --dry-run"
}

parse_args() {
  while (( $# > 0 )); do
    case "$1" in
      --dry-run|-n)
        DRY_RUN=1
        shift
        ;;
      --help|-h)
        show_help
        exit 0
        ;;
      --version|-v)
        print -r -- "$APP_NAME $VERSION"
        exit 0
        ;;
      --)
        shift
        if (( $# > 0 )); then
          err "不支持位置参数：$*"
          show_help
          return 2
        fi
        break
        ;;
      *)
        err "未知参数：$1"
        show_help
        return 2
        ;;
    esac
  done
}

#===============================================================================
# 主函数：程序入口
#===============================================================================

# main — 脚本的主入口点
# 1. 解析命令行参数
# 2. 设置 Ctrl+C 信号处理（优雅退出）
# 3. 进入交互式菜单循环，直到用户选择退出
main() {
  parse_args "$@" || return $?
  validate_environment || return 1
  init_logging || return 1

  # 捕获中断/终止信号，打印日志位置后优雅退出
  trap 'print "\n已取消。日志：$LOG_FILE"; exit 130' INT TERM HUP

  # 主循环：显示菜单 → 读取选择 → 执行操作 → 暂停 → 重复
  while true; do
    show_header
    show_disk_space
    show_menu

    local choice
    if ! read "choice?输入选项：" </dev/tty; then
      print ""
      ok "输入已结束。日志保存在：$LOG_FILE"
      return 0
    fi

    # 使用 ${choice:l} 将输入转为小写，支持大小写不敏感的匹配
    case "${choice:l}" in
      1) run_menu_action safe_quick_cleanup; pause_enter || return 0 ;;
      2) run_menu_action clean_xcode; pause_enter || return 0 ;;
      3) run_menu_action clean_homebrew; pause_enter || return 0 ;;
      4) run_menu_action clean_docker; pause_enter || return 0 ;;
      5) run_menu_action clean_node; pause_enter || return 0 ;;
      6) run_menu_action clean_swift_ios_deps; pause_enter || return 0 ;;
      7) run_menu_action clean_python_ruby_java_android; pause_enter || return 0 ;;
      8) run_menu_action clean_go_rust_flutter; pause_enter || return 0 ;;
      9) run_menu_action clean_editor_ide_caches; pause_enter || return 0 ;;
      0) run_menu_action clean_system_caches_logs; pause_enter || return 0 ;;
      a) run_menu_action clean_messaging_apps; pause_enter || return 0 ;;
      b) run_menu_action scan_space_usage; pause_enter || return 0 ;;
      c) run_menu_action open_manual_cleanup_locations; pause_enter || return 0 ;;
      d) run_menu_action regular_cleanup_bundle; pause_enter || return 0 ;;
      e)
        # 切换 dry-run 模式：开 ↔ 关
        if (( DRY_RUN )); then
          DRY_RUN=0
          ok "dry-run 已关闭。"
        else
          DRY_RUN=1
          ok "dry-run 已开启。"
        fi
        pause_enter || return 0
        ;;
      q|quit|exit)
        # 退出脚本
        print ""
        ok "结束。日志保存在：$LOG_FILE"
        return 0
        ;;
      *)
        warn "未知选项。"
        pause_enter || return 0
        ;;
    esac
  done
}

# 脚本入口：直接执行时调用 main；被测试脚本 source 时只加载函数。
if [[ "${ZSH_EVAL_CONTEXT:-toplevel}" == "toplevel" ]]; then
  main "$@"
fi
