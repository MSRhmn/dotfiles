#!/usr/bin/env bash

set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export DOTFILES_DIR
TEST_ROOT=$(mktemp -d)
trap 'rm -rf -- "$TEST_ROOT"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

assert_symlink_to() {
  local link_path="$1"
  local target_path="$2"

  [[ -L "$link_path" ]] || fail "expected symlink at $link_path"
  [[ "$(readlink -f -- "$link_path")" == "$(readlink -f -- "$target_path")" ]] ||
    fail "$link_path does not point to $target_path"
}

test_ff() {
  local test_home="$TEST_ROOT/ff-home"
  local fake_bin="$TEST_ROOT/fake-bin"
  local fixture="$test_home/Documents/Target File.txt"
  local no_match_output

  mkdir -p "$test_home/Documents" "$fake_bin"
  : >"$fixture"

  cat >"$fake_bin/fd" <<'EOF'
#!/usr/bin/env bash
if [[ "${FF_MODE:-match}" == "match" ]]; then
  printf '%s\n' "$FF_FIXTURE_PATH"
fi
EOF

  cat >"$fake_bin/fzf" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$FF_ARGS_FILE"
cat >"$FF_INPUT_FILE"
IFS= read -r first_match <"$FF_INPUT_FILE"
printf '%s\n' "$first_match"
EOF

  cat >"$fake_bin/xdg-open" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$1" >"$FF_OPENED_FILE"
EOF

  chmod +x "$fake_bin/fd" "$fake_bin/fzf" "$fake_bin/xdg-open"

  HOME="$test_home" \
    PATH="$fake_bin:$PATH" \
    FF_FIXTURE_PATH="$fixture" \
    FF_ARGS_FILE="$TEST_ROOT/fzf-args" \
    FF_INPUT_FILE="$TEST_ROOT/fzf-input" \
    FF_OPENED_FILE="$TEST_ROOT/opened-directory" \
    bash -c 'source <(sed -n "/^ff() {$/,/^}/p" "$DOTFILES_DIR/.bashrc"); ff Target' \
    || fail "ff failed to select a matching file"

  [[ "$(cat "$TEST_ROOT/fzf-input")" == "$fixture" ]] ||
    fail "ff did not pass the full file path to fzf"
  ! grep -Fq -- '--with-nth=-1' "$TEST_ROOT/fzf-args" ||
    fail "ff is hiding directory components in the result list"
  grep -Fq 'Path: %s' "$TEST_ROOT/fzf-args" ||
    fail "ff preview does not display the selected file path"
  [[ "$(cat "$TEST_ROOT/opened-directory")" == "$(dirname "$fixture")" ]] ||
    fail "ff did not open the selected file's containing directory"

  if no_match_output=$(
    HOME="$test_home" \
      PATH="$fake_bin:$PATH" \
      FF_MODE=nomatch \
      FF_FIXTURE_PATH="$fixture" \
      bash -c 'source <(sed -n "/^ff() {$/,/^}/p" "$DOTFILES_DIR/.bashrc"); ff missing' 2>&1
  ); then
    fail "ff should return failure when no files match"
  fi
  [[ "$no_match_output" == *"ff: no files matched 'missing'."* ]] ||
    fail "ff did not explain the no-match result"
}

test_symlink_setup() {
  local test_home="$TEST_ROOT/link-home"
  local backup_root="$TEST_ROOT/link-home/.dotfiles-backup"
  local backup_count_before
  local backup_count_after

  mkdir -p "$test_home/bin"
  printf 'local command to preserve\n' >"$test_home/bin/ubuntu_script.sh"
  printf 'local bash configuration to preserve\n' >"$test_home/.bashrc"

  HOME="$test_home" "$DOTFILES_DIR/make_symlinks.sh" >/dev/null ||
    fail "make_symlinks.sh failed on its first run"

  for script in install_script.sh update_script.sh ubuntu_script.sh; do
    assert_symlink_to "$test_home/bin/$script" "$DOTFILES_DIR/$script"
  done
  for config in .bashrc .bash_aliases .profile .gitconfig; do
    assert_symlink_to "$test_home/$config" "$DOTFILES_DIR/$config"
  done

  [[ -d "$backup_root" ]] || fail "backup root was not created"
  [[ "$(cat "$(find "$backup_root" -type f -path '*/bin/ubuntu_script.sh' -print -quit)")" == "local command to preserve" ]] ||
    fail "existing ubuntu_script.sh was not preserved in the backup"
  [[ "$(cat "$(find "$backup_root" -type f -name .bashrc -print -quit)")" == "local bash configuration to preserve" ]] ||
    fail "existing .bashrc was not preserved in the backup"

  backup_count_before=$(find "$backup_root" -mindepth 1 -maxdepth 1 -type d | wc -l)
  HOME="$test_home" "$DOTFILES_DIR/make_symlinks.sh" >/dev/null ||
    fail "make_symlinks.sh failed on a rerun"
  backup_count_after=$(find "$backup_root" -mindepth 1 -maxdepth 1 -type d | wc -l)
  [[ "$backup_count_before" == "$backup_count_after" ]] ||
    fail "rerunning make_symlinks.sh created an unnecessary backup"
}

test_ff
test_symlink_setup
echo "All dotfiles tests passed."
