# Zenith Quickstart

> [!IMPORTANT]
> ## Under construction
>
> This quickstart is public for early orientation, but the setup flow and documentation are still being actively hardened.

This is a project-neutral and person-neutral quickstart for setting up a Zenith Quickstart local Hermes operator environment.

Top-level files:

```text
README.md        human walkthrough
hermes-init.md   master prompt to paste into Hermes after setup
setup/           human setup docs
scripts/         setup/install helper scripts
prompts/         staged paste-ready Hermes prompts
vault-template/  canonical ~/Zenith Quickstart Vault shape
hermes/          local skills and sanitized local-vault plugin
context-templates/ neutral self-context templates
docs/            safety and workflow references
```

## First action

Install prerequisites and Hermes, then run:

```bash
chmod +x scripts/install-zenith-quickstart.sh
./scripts/install-zenith-quickstart.sh
cd "$HOME/Zenith Quickstart Vault"
hermes
```

Paste `hermes-init.md` into Hermes.

### Installer destinations and repeat runs

The installer uses these destinations by default:

- Vault: `$HOME/Zenith Quickstart Vault`
- Hermes skills and plugins: a nonempty `$HERMES_HOME`, or `$HOME/.hermes` when
  `HERMES_HOME` is unset or empty

For an isolated or nonstandard installation, set absolute destination paths:

```bash
ZENITH_QUICKSTART_VAULT_DIR="/absolute/path/to/Zenith Vault" \
ZENITH_QUICKSTART_HERMES_DIR="/absolute/path/to/.hermes" \
./scripts/install-zenith-quickstart.sh
```

The destinations must be nonempty, must not be `/`, must not contain control
characters, must not overlap lexically or after filesystem resolution
(including case and Unicode-normalization aliases), and must not traverse
symbolic links. The installer adds missing vault and skill files without
replacing files already present. It manages only the bundled
`plugins/local-vault` directory: that plugin is staged and validated before it
replaces an earlier copy, and the earlier copy is restored if activation fails.

The `hermes` executable is resolved through `PATH`. If Hermes is missing or the
plugin cannot be enabled, the installer exits with an actionable error and can
be rerun after the problem is fixed. Plugin activation receives the selected
Hermes directory as `HERMES_HOME`; an explicit
`ZENITH_QUICKSTART_HERMES_DIR` takes precedence over an ambient `HERMES_HOME`.

## Required Hermes preset

Enable: terminal, file, skills, web/search, clarify, and memory/todo/session_search if available.

Keep disabled by default: computer_use, browser, image_gen, tts, homeassistant.

Terminal is mandatory. Desktop computer-control is not used.

## Runtime ontology

```text
~/Zenith Quickstart Vault/
  AGENTS.md
  capture/archive/
  notes/                 maps are ordinary notes here
  projects/
  initiatives/
  repos/<project-repo>/
  workspace/project/
    wiki/
    handoff/ready-for-review/
    handoff/from-review/
    screenshots/
    decisions/
    inbox/
    outbox/
  .hermes/skills/
```

Do not create root `maps/`, `wiki/`, or `release/` folders.

## Sanitized local-vault plugin

The bundled plugin at `hermes/plugins/local-vault/` includes only local vault helpers:

- `local_vault_daily_note_log`
- `local_vault_daily_todo`

It excludes client registries, deployment hooks, token scripts, private examples, caches, and credentials.

## Safety

Never copy or commit `.env`, OAuth files, raw tokens, client secrets, auth files, databases, private memories, private goals, or Hermes session files.
