#!/bin/zsh

emulate -R zsh
setopt ERR_EXIT NO_UNSET PIPE_FAIL

SCRIPT_DIR="${0:A:h}"
PROJECT_DIR="${SCRIPT_DIR:h}"
TEST_HOME="$(mktemp -d "${TMPDIR:-/tmp}/mac-dev-clean-test.XXXXXX")"

cleanup() {
  /bin/rm -rf -- "$TEST_HOME"
}
trap cleanup EXIT INT TERM HUP

export HOME="$TEST_HOME"
export LOG_FILE="$TEST_HOME/test.log"
source "$PROJECT_DIR/mac-dev-clean.zsh"
LOG_FILE="$TEST_HOME/test.log"
: > "$LOG_FILE"

fail() {
  print -u2 -r -- "FAIL: $*"
  return 1
}

assert_dangerous() {
  is_dangerous_path "$1" || fail "应拒绝路径：$1"
}

assert_safe() {
  if is_dangerous_path "$1"; then
    fail "应允许路径：$1"
  fi
}

assert_dangerous ""
assert_dangerous "/"
assert_dangerous "$HOME"
assert_dangerous "/System/Library/Caches"
assert_dangerous "/Library/Caches/example"
assert_dangerous "/opt/project/node_modules"
assert_dangerous "/Users/Shared/node_modules"
assert_safe "$HOME/Library/Caches/example"
assert_safe "$HOME/Projects/demo/node_modules"
assert_safe "${TMPDIR}com.example/cache"

mkdir -p "$HOME/Library/Caches/demo/child" "$HOME/remove-me"
touch "$HOME/Library/Caches/demo/child/data" "$HOME/remove-me/data"

# zsh 的小写 path 是特殊参数；调用大小显示后 PATH 必须保持不变。
original_path="$PATH"
print_size "$HOME/Library/Caches/demo" "size test" >/dev/null
[[ "$PATH" == "$original_path" ]] || fail "print_size 修改了 PATH"

DRY_RUN=1
remove_path_noask "$HOME/remove-me" "dry-run test" >/dev/null
[[ -e "$HOME/remove-me/data" ]] || fail "dry-run 删除了文件"
(( COMMANDS_PLANNED == 1 )) || fail "dry-run 计数错误"

DRY_RUN=0
remove_dir_contents_noask "$HOME/Library/Caches/demo" "contents test" >/dev/null
[[ -d "$HOME/Library/Caches/demo" ]] || fail "目录本身被删除"
[[ -z "$(find "$HOME/Library/Caches/demo" -mindepth 1 -print -quit)" ]] || fail "目录内容未清空"

remove_path_noask "$HOME/remove-me" "remove test" >/dev/null
[[ ! -e "$HOME/remove-me" ]] || fail "路径未删除"
(( COMMANDS_EXECUTED == 2 && COMMANDS_FAILED == 0 )) || fail "执行统计错误"

print -r -- "PASS: mac-dev-clean 安全守卫、dry-run、PATH 和删除语义"
