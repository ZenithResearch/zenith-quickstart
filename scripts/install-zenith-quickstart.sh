#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

die() {
  printf 'Zenith Quickstart install error: %s\n' "$*" >&2
  exit 1
}

destination_from_env() {
  local variable_name="$1"
  local default_value="$2"
  local is_set="$3"
  local value="$4"

  if [[ "$is_set" == "x" ]]; then
    [[ -n "$value" ]] || die "$variable_name must not be empty."
    printf '%s\n' "$value"
  else
    printf '%s\n' "$default_value"
  fi
}

validate_destination() {
  local label="$1"
  local path="$2"
  local current=""
  local component
  local -a components

  [[ -n "$path" ]] || die "$label must not be empty."
  case "$path" in
    *[$'\001'-$'\037'$'\177']*) die "$label must not contain control characters." ;;
  esac
  [[ "$path" == /* ]] || die "$label must be an absolute path: $path"

  while [[ "$path" == *'//'* ]]; do
    path="${path//\/\//\/}"
  done
  while [[ "$path" != "/" && "$path" == */ ]]; do
    path="${path%/}"
  done

  [[ "$path" != "/" ]] || die "$label must not be the filesystem root."
  case "/${path#/}/" in
    *'/./'*|*'/../'*) die "$label must not contain . or .. path components: $path" ;;
  esac

  IFS='/' read -r -a components <<< "${path#/}"
  for component in "${components[@]}"; do
    [[ -n "$component" ]] || continue
    current="$current/$component"
    [[ ! -L "$current" ]] || die "$label must not traverse a symbolic link: $current"
  done

  printf '%s\n' "$path"
}

paths_overlap() {
  local left="$1"
  local right="$2"
  local left_folded
  local right_folded

  if [[ "$left" == "$right" || "$left" == "$right/"* || "$right" == "$left/"* ]]; then
    return 0
  fi

  left_folded="$(printf '%s' "$left" | LC_ALL=C tr '[:upper:]' '[:lower:]')"
  right_folded="$(printf '%s' "$right" | LC_ALL=C tr '[:upper:]' '[:lower:]')"
  [[ "$left_folded" == "$right_folded" || "$left_folded" == "$right_folded/"* \
    || "$right_folded" == "$left_folded/"* ]]
}

preflight_packaged_tree() {
  local source="$1"
  local linked_item
  local unsafe_file

  [[ -d "$source" ]] || return 0

  linked_item="$(find "$source" -type l -print -quit)"
  [[ -z "$linked_item" ]] || die "Packaged content must not contain symbolic links: $linked_item"

  unsafe_file="$(find "$source" -type f \( \
    -iname '.env' -o -iname '.env.*' \
    -o -iname '*.db' -o -iname '*.db-*' \
    -o -iname '*.sqlite' -o -iname '*.sqlite-*' \
    -o -iname '*.sqlite3' -o -iname '*.sqlite3-*' \
    -o -iname '*.pem' -o -iname '*.key' \
    -o -iname '*oauth*.json' -o -iname '*credential*.json' \
    -o -iname '*token*.json' -o -iname '*auth*.json' \
    -o -iname '*session*.json' -o -iname '*.session' -o -iname '*.session.json' \
    -o -ipath '*/session/*' -o -ipath '*/sessions/*' \
    \) -print -quit)"
  [[ -z "$unsafe_file" ]] \
    || die "Packaged content contains a prohibited secret, database, auth, or session artifact: $unsafe_file"
}

copy_tree_additive() {
  local source="$1"
  local destination="$2"
  local source_item
  local relative
  local target
  local target_parent

  [[ -d "$source" ]] || return 0
  while IFS= read -r -d '' source_item; do
    relative="${source_item#"$source"/}"
    target="$destination/$relative"
    [[ ! -L "$target" ]] || die "Additive content must not traverse a symbolic link: $target"
    target_parent="$(dirname "$target")"
    if [[ ! -d "$target_parent" ]]; then
      printf 'Preserving existing non-directory and skipping packaged item: %s\n' "$target_parent" >&2
      continue
    fi

    if [[ -d "$source_item" && ! -L "$source_item" ]]; then
      if [[ -e "$target" && ! -d "$target" ]]; then
        printf 'Preserving existing non-directory: %s\n' "$target" >&2
      else
        mkdir -p "$target"
      fi
    elif [[ -L "$source_item" ]]; then
      die "Packaged additive content must not contain symbolic links: $source_item"
    elif [[ ! -e "$target" && ! -L "$target" ]]; then
      cp -p "$source_item" "$target"
    fi
  done < <(find "$source" -mindepth 1 -print0)
}

validate_plugin_package() {
  local plugin_dir="$1"

  [[ -f "$plugin_dir/plugin.yaml" ]] || die "The local-vault plugin is missing plugin.yaml."
  grep -Eq '^name:[[:space:]]*local-vault[[:space:]]*$' "$plugin_dir/plugin.yaml" \
    || die "The packaged plugin.yaml does not declare local-vault."
}

PLUGIN_STAGE=""
PLUGIN_BACKUP=""
PLUGIN_TARGET=""
PLUGIN_ACTIVATION_SUCCEEDED=0

cleanup_plugin_swap() {
  local status=$?
  trap - EXIT

  if [[ "$PLUGIN_ACTIVATION_SUCCEEDED" -eq 1 ]]; then
    if [[ -n "$PLUGIN_BACKUP" && ( -e "$PLUGIN_BACKUP" || -L "$PLUGIN_BACKUP" ) ]]; then
      rm -rf "$PLUGIN_BACKUP"
    fi
  elif [[ -n "$PLUGIN_BACKUP" && ( -e "$PLUGIN_BACKUP" || -L "$PLUGIN_BACKUP" ) ]]; then
    if [[ -n "$PLUGIN_TARGET" && ( -e "$PLUGIN_TARGET" || -L "$PLUGIN_TARGET" ) ]]; then
      rm -rf "$PLUGIN_TARGET"
    fi
    mv "$PLUGIN_BACKUP" "$PLUGIN_TARGET"
    printf 'Restored the previous local-vault plugin after an incomplete install.\n' >&2
  elif [[ -n "$PLUGIN_STAGE" && ! -e "$PLUGIN_STAGE" && ! -L "$PLUGIN_STAGE" \
    && -n "$PLUGIN_TARGET" && ( -e "$PLUGIN_TARGET" || -L "$PLUGIN_TARGET" ) ]]; then
    rm -rf "$PLUGIN_TARGET"
  fi

  if [[ -n "$PLUGIN_STAGE" && ( -e "$PLUGIN_STAGE" || -L "$PLUGIN_STAGE" ) ]]; then
    rm -rf "$PLUGIN_STAGE"
  fi

  exit "$status"
}

trap cleanup_plugin_swap EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

HOME_DIR="${HOME:-}"
[[ -n "$HOME_DIR" ]] || die 'HOME must be set.'

VAULT="$(destination_from_env ZENITH_QUICKSTART_VAULT_DIR "$HOME_DIR/Zenith Quickstart Vault" \
  "${ZENITH_QUICKSTART_VAULT_DIR+x}" "${ZENITH_QUICKSTART_VAULT_DIR-}")"
HERMES_DEFAULT="$HOME_DIR/.hermes"
if [[ "${HERMES_HOME+x}" == "x" && -n "${HERMES_HOME-}" ]]; then
  HERMES_DEFAULT="$HERMES_HOME"
fi
HERMES_DIR="$(destination_from_env ZENITH_QUICKSTART_HERMES_DIR "$HERMES_DEFAULT" \
  "${ZENITH_QUICKSTART_HERMES_DIR+x}" "${ZENITH_QUICKSTART_HERMES_DIR-}")"
VAULT="$(validate_destination ZENITH_QUICKSTART_VAULT_DIR "$VAULT")"
HERMES_DIR="$(validate_destination ZENITH_QUICKSTART_HERMES_DIR "$HERMES_DIR")"

if paths_overlap "$VAULT" "$HERMES_DIR"; then
  die "Vault and Hermes destinations must not overlap: '$VAULT' and '$HERMES_DIR'"
fi

SKILLS_DIR="$HERMES_DIR/skills"
PLUGINS_DIR="$HERMES_DIR/plugins"
PLUGIN_SOURCE="$ROOT/hermes/plugins/local-vault"
PLUGIN_TARGET="$PLUGINS_DIR/local-vault"

validate_destination 'Hermes skills directory' "$SKILLS_DIR" >/dev/null
validate_destination 'Hermes plugins directory' "$PLUGINS_DIR" >/dev/null
preflight_packaged_tree "$ROOT/vault-template"
preflight_packaged_tree "$ROOT/hermes/skills"
preflight_packaged_tree "$PLUGIN_SOURCE"
if [[ -d "$PLUGIN_SOURCE" ]]; then
  validate_plugin_package "$PLUGIN_SOURCE"
fi

mkdir -p "$VAULT" "$HERMES_DIR"
VAULT_PHYSICAL="$(cd -- "$VAULT" && /bin/pwd -P)"
HERMES_PHYSICAL="$(cd -- "$HERMES_DIR" && /bin/pwd -P)"
if paths_overlap "$VAULT_PHYSICAL" "$HERMES_PHYSICAL"; then
  die "Vault and Hermes destinations resolve to overlapping filesystem paths: '$VAULT_PHYSICAL' and '$HERMES_PHYSICAL'"
fi

mkdir -p "$SKILLS_DIR" "$PLUGINS_DIR"
copy_tree_additive "$ROOT/vault-template" "$VAULT"
copy_tree_additive "$ROOT/hermes/skills" "$SKILLS_DIR"

if [[ -d "$PLUGIN_SOURCE" ]]; then
  PLUGIN_STAGE="$(mktemp -d "$PLUGINS_DIR/.local-vault.stage.XXXXXX")"
  cp -R "$PLUGIN_SOURCE/." "$PLUGIN_STAGE/"
  preflight_packaged_tree "$PLUGIN_STAGE"
  validate_plugin_package "$PLUGIN_STAGE"

  PLUGIN_BACKUP="$PLUGINS_DIR/.local-vault.backup.$$"
  [[ ! -e "$PLUGIN_BACKUP" && ! -L "$PLUGIN_BACKUP" ]] || die "Plugin backup path already exists: $PLUGIN_BACKUP"
  if [[ -e "$PLUGIN_TARGET" || -L "$PLUGIN_TARGET" ]]; then
    [[ ! -L "$PLUGIN_TARGET" ]] || die "Managed plugin destination must not be a symbolic link: $PLUGIN_TARGET"
    mv "$PLUGIN_TARGET" "$PLUGIN_BACKUP"
  fi
  if [[ "${ZENITH_QUICKSTART_TEST_INTERRUPT_AFTER_PLUGIN_BACKUP:-}" == "1" ]]; then
    kill -TERM "$$"
  fi
  mv "$PLUGIN_STAGE" "$PLUGIN_TARGET"

  if ! command -v hermes >/dev/null 2>&1; then
    die "Hermes is not available on PATH, so local-vault could not be enabled. Install Hermes and rerun this installer."
  fi
  if ! HERMES_HOME="$HERMES_DIR" hermes plugins enable local-vault; then
    die "Hermes could not enable local-vault. Fix the reported Hermes error and rerun this installer."
  fi

  PLUGIN_ACTIVATION_SUCCEEDED=1
  if [[ -e "$PLUGIN_BACKUP" || -L "$PLUGIN_BACKUP" ]]; then
    rm -rf "$PLUGIN_BACKUP"
  fi
  PLUGIN_BACKUP=""
  PLUGIN_STAGE=""
fi

printf "Zenith Quickstart package install complete. Restart Hermes, cd into '%s', then paste hermes-init.md.\n" "$VAULT"
