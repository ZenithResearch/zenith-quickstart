#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
INSTALLER="$ROOT/scripts/install-zenith-quickstart.sh"
TEMP_PARENT="${TMPDIR:-/tmp}"
if [[ "$(uname -s)" == "Darwin" ]]; then
  TEMP_PARENT="/private/tmp"
fi
TEST_ROOT="$(mktemp -d "$TEMP_PARENT/zenith-quickstart installer tests.XXXXXX")"
FAKE_BIN="$TEST_ROOT/fake bin"
OUTPUT="$TEST_ROOT/installer-output.txt"
HERMES_TEST_LOG="$TEST_ROOT/hermes.log"

cleanup() {
  local status=$?
  if [[ "$status" -ne 0 && -f "$OUTPUT" ]]; then
    printf '%s\n' '--- installer output ---' >&2
    sed -n '1,240p' "$OUTPUT" >&2
  fi
  rm -rf "$TEST_ROOT"
  exit "$status"
}
trap cleanup EXIT

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

assert_file() {
  [[ -f "$1" ]] || fail "expected file: $1"
}

assert_missing() {
  [[ ! -e "$1" && ! -L "$1" ]] || fail "expected path to be absent: $1"
}

assert_contains() {
  local expected="$1"
  local file="$2"
  grep -Fq "$expected" "$file" || fail "expected '$expected' in $file"
}

assert_equals() {
  local expected="$1"
  local actual="$2"
  [[ "$expected" == "$actual" ]] || fail "expected '$expected', got '$actual'"
}

run_installer() {
  local vault="$1"
  local hermes_dir="$2"
  local mode="${3:-success}"
  local interrupt_after_backup="${4:-0}"
  : > "$OUTPUT"
  env \
    PATH="$FAKE_BIN:/usr/bin:/bin" \
    HERMES_HOME="$TEST_ROOT/ignored ambient hermes" \
    HERMES_TEST_LOG="$HERMES_TEST_LOG" \
    HERMES_TEST_MODE="$mode" \
    ZENITH_QUICKSTART_TEST_INTERRUPT_AFTER_PLUGIN_BACKUP="$interrupt_after_backup" \
    ZENITH_QUICKSTART_VAULT_DIR="$vault" \
    ZENITH_QUICKSTART_HERMES_DIR="$hermes_dir" \
    "$INSTALLER" >"$OUTPUT" 2>&1
}

expect_failure() {
  if "$@"; then
    fail "command unexpectedly succeeded: $*"
  fi
}

mkdir -p "$FAKE_BIN"
apply_fake_hermes="$FAKE_BIN/hermes"
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'printf "HERMES_HOME=%s args=%s\n" "${HERMES_HOME-}" "$*" >> "${HERMES_TEST_LOG:?}"' \
  'case "${HERMES_TEST_MODE:-success}" in' \
  '  success) exit 0 ;;' \
  '  failure) printf "simulated activation failure\n" >&2; exit 23 ;;' \
  '  terminate) kill -TERM "$PPID"; exit 0 ;;' \
  '  *) exit 24 ;;' \
  'esac' > "$apply_fake_hermes"
chmod +x "$apply_fake_hermes"

printf 'Running first-install, preservation, dotfile, and whitespace checks...\n'
CASE_ONE="$TEST_ROOT/case one with spaces"
VAULT_ONE="$CASE_ONE/Zenith Vault"
HERMES_ONE="$CASE_ONE/Hermes Home"
mkdir -p "$VAULT_ONE/notes" "$HERMES_ONE/skills/hermes-local-operator" \
  "$HERMES_ONE/plugins/local-vault"
printf 'user-owned agents\n' > "$VAULT_ONE/AGENTS.md"
printf 'user note\n' > "$VAULT_ONE/notes/user-created.md"
printf 'user-owned directory collision\n' > "$VAULT_ONE/initiatives"
printf 'user skill\n' > "$HERMES_ONE/skills/hermes-local-operator/SKILL.md"
printf 'user-owned skill collision\n' > "$HERMES_ONE/skills/zenith-quickstart-good-night"
printf 'stale plugin\n' > "$HERMES_ONE/plugins/local-vault/stale.txt"
: > "$HERMES_TEST_LOG"
run_installer "$VAULT_ONE" "$HERMES_ONE"
assert_equals 'user-owned agents' "$(cat "$VAULT_ONE/AGENTS.md")"
assert_equals 'user note' "$(cat "$VAULT_ONE/notes/user-created.md")"
assert_equals 'user-owned directory collision' "$(cat "$VAULT_ONE/initiatives")"
assert_equals 'user skill' "$(cat "$HERMES_ONE/skills/hermes-local-operator/SKILL.md")"
assert_equals 'user-owned skill collision' "$(cat "$HERMES_ONE/skills/zenith-quickstart-good-night")"
assert_file "$VAULT_ONE/repos/.gitkeep"
assert_file "$VAULT_ONE/projects/first-project.md"
assert_file "$HERMES_ONE/skills/github-pr-basics/SKILL.md"
assert_file "$HERMES_ONE/plugins/local-vault/plugin.yaml"
assert_missing "$HERMES_ONE/plugins/local-vault/stale.txt"
assert_contains "HERMES_HOME=$HERMES_ONE args=plugins enable local-vault" "$HERMES_TEST_LOG"
UNSAFE_INSTALLED_FILE="$(find "$HERMES_ONE/plugins/local-vault" -type f \( \
  -name '.env' -o -name '.env.*' -o -name '*.db' -o -name '*.sqlite' \
  -o -name '*.sqlite3' -o -name '*.pem' -o -name '*.key' \
  -o -name 'credentials*.json' -o -name 'oauth*.json' -o -name '*token*.json' \
  \) -print -quit)"
[[ -z "$UNSAFE_INSTALLED_FILE" ]] || fail "unsafe artifact was installed: $UNSAFE_INSTALLED_FILE"

printf 'Running repeat-install and managed-boundary checks...\n'
printf 'after first run\n' > "$VAULT_ONE/notes/after-first-run.md"
mkdir -p "$HERMES_ONE/skills/user-skill" "$HERMES_ONE/plugins/unrelated-plugin"
printf 'keep skill\n' > "$HERMES_ONE/skills/user-skill/SKILL.md"
printf 'keep plugin\n' > "$HERMES_ONE/plugins/unrelated-plugin/marker.txt"
printf 'stale again\n' > "$HERMES_ONE/plugins/local-vault/stale-again.txt"
run_installer "$VAULT_ONE" "$HERMES_ONE"
assert_equals 'after first run' "$(cat "$VAULT_ONE/notes/after-first-run.md")"
assert_equals 'keep skill' "$(cat "$HERMES_ONE/skills/user-skill/SKILL.md")"
assert_equals 'keep plugin' "$(cat "$HERMES_ONE/plugins/unrelated-plugin/marker.txt")"
assert_missing "$HERMES_ONE/plugins/local-vault/stale-again.txt"

printf 'Running default-destination compatibility check...\n'
DEFAULT_HOME="$TEST_ROOT/default home"
env \
  -u HERMES_HOME \
  HOME="$DEFAULT_HOME" \
  PATH="$FAKE_BIN:/usr/bin:/bin" \
  HERMES_TEST_LOG="$HERMES_TEST_LOG" \
  HERMES_TEST_MODE=success \
  "$INSTALLER" >"$OUTPUT" 2>&1
assert_file "$DEFAULT_HOME/Zenith Quickstart Vault/AGENTS.md"
assert_file "$DEFAULT_HOME/.hermes/skills/github-pr-basics/SKILL.md"
assert_file "$DEFAULT_HOME/.hermes/plugins/local-vault/plugin.yaml"
assert_contains "HERMES_HOME=$DEFAULT_HOME/.hermes args=plugins enable local-vault" "$HERMES_TEST_LOG"

printf 'Running ambient-HERMES_HOME compatibility check...\n'
AMBIENT_CASE="$TEST_ROOT/ambient home case"
AMBIENT_HERMES="$AMBIENT_CASE/custom hermes"
env \
  HOME="$AMBIENT_CASE/home" \
  HERMES_HOME="$AMBIENT_HERMES" \
  PATH="$FAKE_BIN:/usr/bin:/bin" \
  HERMES_TEST_LOG="$HERMES_TEST_LOG" \
  HERMES_TEST_MODE=success \
  "$INSTALLER" >"$OUTPUT" 2>&1
assert_file "$AMBIENT_HERMES/plugins/local-vault/plugin.yaml"
assert_contains "HERMES_HOME=$AMBIENT_HERMES args=plugins enable local-vault" "$HERMES_TEST_LOG"

printf 'Running invalid-destination checks...\n'
expect_failure env PATH="$FAKE_BIN:/usr/bin:/bin" \
  ZENITH_QUICKSTART_VAULT_DIR='' \
  ZENITH_QUICKSTART_HERMES_DIR="$TEST_ROOT/valid-hermes" \
  "$INSTALLER" >"$OUTPUT" 2>&1
assert_contains 'must not be empty' "$OUTPUT"

expect_failure env PATH="$FAKE_BIN:/usr/bin:/bin" \
  ZENITH_QUICKSTART_VAULT_DIR='relative/vault' \
  ZENITH_QUICKSTART_HERMES_DIR="$TEST_ROOT/valid-hermes" \
  "$INSTALLER" >"$OUTPUT" 2>&1
assert_contains 'must be an absolute path' "$OUTPUT"

expect_failure env PATH="$FAKE_BIN:/usr/bin:/bin" \
  ZENITH_QUICKSTART_VAULT_DIR='/' \
  ZENITH_QUICKSTART_HERMES_DIR="$TEST_ROOT/valid-hermes" \
  "$INSTALLER" >"$OUTPUT" 2>&1
assert_contains 'must not be the filesystem root' "$OUTPUT"

OVERLAP="$TEST_ROOT/overlap"
expect_failure env PATH="$FAKE_BIN:/usr/bin:/bin" \
  ZENITH_QUICKSTART_VAULT_DIR="$OVERLAP" \
  ZENITH_QUICKSTART_HERMES_DIR="$OVERLAP/.hermes" \
  "$INSTALLER" >"$OUTPUT" 2>&1
assert_contains 'must not overlap' "$OUTPUT"

CASE_VARIANT_ROOT="$TEST_ROOT/CaseVariantRoot"
expect_failure env PATH="$FAKE_BIN:/usr/bin:/bin" \
  ZENITH_QUICKSTART_VAULT_DIR="$CASE_VARIANT_ROOT" \
  ZENITH_QUICKSTART_HERMES_DIR="$TEST_ROOT/casevariantroot/hermes" \
  "$INSTALLER" >"$OUTPUT" 2>&1
assert_contains 'must not overlap' "$OUTPUT"

printf 'Running Unicode filesystem-alias check when supported...\n'
UNICODE_ALIAS_BASE="$TEST_ROOT/unicode alias"
UNICODE_STORED_NAME=$'\303\205'
UNICODE_EQUIVALENT_NAME=$'a\314\212'
UNICODE_STORED_PATH="$UNICODE_ALIAS_BASE/$UNICODE_STORED_NAME"
UNICODE_EQUIVALENT_PATH="$UNICODE_ALIAS_BASE/$UNICODE_EQUIVALENT_NAME"
mkdir -p "$UNICODE_STORED_PATH"
printf 'preexisting sentinel\n' > "$UNICODE_STORED_PATH/sentinel.txt"
if [[ -d "$UNICODE_EQUIVALENT_PATH" ]]; then
  expect_failure env PATH="$FAKE_BIN:/usr/bin:/bin" \
    ZENITH_QUICKSTART_VAULT_DIR="$UNICODE_STORED_PATH" \
    ZENITH_QUICKSTART_HERMES_DIR="$UNICODE_EQUIVALENT_PATH" \
    "$INSTALLER" >"$OUTPUT" 2>&1
  assert_contains 'resolve to overlapping filesystem paths' "$OUTPUT"
  assert_equals 'preexisting sentinel' "$(cat "$UNICODE_STORED_PATH/sentinel.txt")"
  assert_missing "$UNICODE_STORED_PATH/AGENTS.md"
  assert_missing "$UNICODE_STORED_PATH/skills"
  assert_missing "$UNICODE_STORED_PATH/plugins"
else
  printf 'Filesystem treats Unicode case/normalization variants as distinct; alias assertion skipped.\n'
fi

expect_failure env PATH="$FAKE_BIN:/usr/bin:/bin" \
  ZENITH_QUICKSTART_VAULT_DIR="$OVERLAP/vault" \
  ZENITH_QUICKSTART_HERMES_DIR="$OVERLAP" \
  "$INSTALLER" >"$OUTPUT" 2>&1
assert_contains 'must not overlap' "$OUTPUT"

SYMLINK_OUTSIDE="$TEST_ROOT/symlink-outside"
mkdir -p "$SYMLINK_OUTSIDE"
ln -s "$SYMLINK_OUTSIDE" "$TEST_ROOT/symlink-destination"
expect_failure env PATH="$FAKE_BIN:/usr/bin:/bin" \
  ZENITH_QUICKSTART_VAULT_DIR="$TEST_ROOT/symlink-destination/vault" \
  ZENITH_QUICKSTART_HERMES_DIR="$TEST_ROOT/valid-hermes" \
  "$INSTALLER" >"$OUTPUT" 2>&1
assert_contains 'must not traverse a symbolic link' "$OUTPUT"
assert_missing "$SYMLINK_OUTSIDE/vault"

NEWLINE_ATTACK="$TEST_ROOT/safe"$'\n'"/../symlink-destination/vault"
expect_failure env PATH="$FAKE_BIN:/usr/bin:/bin" \
  ZENITH_QUICKSTART_VAULT_DIR="$NEWLINE_ATTACK" \
  ZENITH_QUICKSTART_HERMES_DIR="$TEST_ROOT/valid-hermes" \
  "$INSTALLER" >"$OUTPUT" 2>&1
assert_contains 'must not contain control characters' "$OUTPUT"
assert_missing "$SYMLINK_OUTSIDE/vault"

for CONTROL_CHARACTER in $'\r' $'\t'; do
  expect_failure env PATH="$FAKE_BIN:/usr/bin:/bin" \
    ZENITH_QUICKSTART_VAULT_DIR="$TEST_ROOT/control${CONTROL_CHARACTER}character/vault" \
    ZENITH_QUICKSTART_HERMES_DIR="$TEST_ROOT/valid-hermes" \
    "$INSTALLER" >"$OUTPUT" 2>&1
  assert_contains 'must not contain control characters' "$OUTPUT"
done

INNER_SYMLINK_VAULT="$TEST_ROOT/inner-symlink-vault"
mkdir -p "$INNER_SYMLINK_VAULT" "$SYMLINK_OUTSIDE/notes"
ln -s "$SYMLINK_OUTSIDE/notes" "$INNER_SYMLINK_VAULT/notes"
expect_failure run_installer "$INNER_SYMLINK_VAULT" "$TEST_ROOT/inner-symlink-hermes"
assert_contains 'Additive content must not traverse a symbolic link' "$OUTPUT"

INNER_SYMLINK_HERMES="$TEST_ROOT/inner-symlink-hermes-root"
mkdir -p "$INNER_SYMLINK_HERMES" "$SYMLINK_OUTSIDE/skills"
ln -s "$SYMLINK_OUTSIDE/skills" "$INNER_SYMLINK_HERMES/skills"
expect_failure run_installer "$TEST_ROOT/inner-symlink-vault-two" "$INNER_SYMLINK_HERMES"
assert_contains 'Hermes skills directory must not traverse a symbolic link' "$OUTPUT"

printf 'Running packaged-content preflight checks...\n'
SOURCE_FIXTURE="$TEST_ROOT/isolated source fixture"
mkdir -p "$SOURCE_FIXTURE"
cp -R "$ROOT/." "$SOURCE_FIXTURE/"
LEGITIMATE_SKILL="$SOURCE_FIXTURE/hermes/skills/oauth-credential-token-auth-session-operator"
mkdir -p "$LEGITIMATE_SKILL"
printf '%s\n' '# Legitimate skill name' > "$LEGITIMATE_SKILL/SKILL.md"
PREFLIGHT_BASE="$TEST_ROOT/preflight legitimate"
env \
  PATH="$FAKE_BIN:/usr/bin:/bin" \
  HERMES_TEST_LOG="$HERMES_TEST_LOG" \
  HERMES_TEST_MODE=success \
  ZENITH_QUICKSTART_VAULT_DIR="$PREFLIGHT_BASE/vault" \
  ZENITH_QUICKSTART_HERMES_DIR="$PREFLIGHT_BASE/hermes" \
  "$SOURCE_FIXTURE/scripts/install-zenith-quickstart.sh" >"$OUTPUT" 2>&1
assert_file "$PREFLIGHT_BASE/hermes/skills/oauth-credential-token-auth-session-operator/SKILL.md"

PROHIBITED_FIXTURES=(
  'vault-template/.env.local'
  'vault-template/capture.db-shm'
  'vault-template/capture.sqlite-wal'
  'hermes/skills/unsafe/private.pem'
  'hermes/skills/unsafe/private.key'
  'hermes/plugins/local-vault/oauth-client.json'
  'hermes/plugins/local-vault/credentials.json'
  'hermes/plugins/local-vault/access-token.json'
  'hermes/plugins/local-vault/auth-state.json'
  'hermes/plugins/local-vault/session-state.json'
  'hermes/skills/unsafe/sessions/thread.jsonl'
)
fixture_index=0
for relative_fixture in "${PROHIBITED_FIXTURES[@]}"; do
  fixture_index=$((fixture_index + 1))
  fixture_path="$SOURCE_FIXTURE/$relative_fixture"
  mkdir -p "$(dirname "$fixture_path")"
  printf 'prohibited test fixture\n' > "$fixture_path"
  UNSAFE_BASE="$TEST_ROOT/preflight unsafe $fixture_index"
  expect_failure env \
    PATH="$FAKE_BIN:/usr/bin:/bin" \
    ZENITH_QUICKSTART_VAULT_DIR="$UNSAFE_BASE/vault" \
    ZENITH_QUICKSTART_HERMES_DIR="$UNSAFE_BASE/hermes" \
    "$SOURCE_FIXTURE/scripts/install-zenith-quickstart.sh" >"$OUTPUT" 2>&1
  assert_contains 'Packaged content contains a prohibited' "$OUTPUT"
  assert_missing "$UNSAFE_BASE/vault"
  assert_missing "$UNSAFE_BASE/hermes"
  rm "$fixture_path"
done

printf 'Running missing-Hermes error check...\n'
MISSING_CASE="$TEST_ROOT/missing hermes case"
expect_failure env \
  PATH="/usr/bin:/bin" \
  ZENITH_QUICKSTART_VAULT_DIR="$MISSING_CASE/vault" \
  ZENITH_QUICKSTART_HERMES_DIR="$MISSING_CASE/hermes" \
  "$INSTALLER" >"$OUTPUT" 2>&1
assert_contains 'Hermes is not available on PATH' "$OUTPUT"
assert_missing "$MISSING_CASE/hermes/plugins/local-vault"

printf 'Running activation-failure rollback check...\n'
FAIL_CASE="$TEST_ROOT/failure case"
FAIL_VAULT="$FAIL_CASE/vault"
FAIL_HERMES="$FAIL_CASE/hermes"
mkdir -p "$FAIL_HERMES/plugins/local-vault"
printf 'previous plugin\n' > "$FAIL_HERMES/plugins/local-vault/previous.txt"
expect_failure run_installer "$FAIL_VAULT" "$FAIL_HERMES" failure
assert_file "$FAIL_HERMES/plugins/local-vault/previous.txt"
assert_missing "$FAIL_HERMES/plugins/local-vault/plugin.yaml"
assert_contains 'could not enable local-vault' "$OUTPUT"
assert_contains 'Restored the previous local-vault plugin' "$OUTPUT"

printf 'Running immediate-post-backup rollback check...\n'
BACKUP_WINDOW_CASE="$TEST_ROOT/backup window case"
BACKUP_WINDOW_VAULT="$BACKUP_WINDOW_CASE/vault"
BACKUP_WINDOW_HERMES="$BACKUP_WINDOW_CASE/hermes"
mkdir -p "$BACKUP_WINDOW_HERMES/plugins/local-vault"
printf 'previous plugin\n' > "$BACKUP_WINDOW_HERMES/plugins/local-vault/previous.txt"
expect_failure run_installer "$BACKUP_WINDOW_VAULT" "$BACKUP_WINDOW_HERMES" success 1
assert_file "$BACKUP_WINDOW_HERMES/plugins/local-vault/previous.txt"
assert_missing "$BACKUP_WINDOW_HERMES/plugins/local-vault/plugin.yaml"
assert_contains 'Restored the previous local-vault plugin' "$OUTPUT"

printf 'Running interrupted-swap rollback check...\n'
INTERRUPT_CASE="$TEST_ROOT/interrupted case"
INTERRUPT_VAULT="$INTERRUPT_CASE/vault"
INTERRUPT_HERMES="$INTERRUPT_CASE/hermes"
mkdir -p "$INTERRUPT_HERMES/plugins/local-vault"
printf 'previous plugin\n' > "$INTERRUPT_HERMES/plugins/local-vault/previous.txt"
expect_failure run_installer "$INTERRUPT_VAULT" "$INTERRUPT_HERMES" terminate
assert_file "$INTERRUPT_HERMES/plugins/local-vault/previous.txt"
assert_missing "$INTERRUPT_HERMES/plugins/local-vault/plugin.yaml"
assert_contains 'Restored the previous local-vault plugin' "$OUTPUT"

printf 'All installer smoke tests passed.\n'
