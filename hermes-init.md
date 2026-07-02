---
title: Hermes Zenith Quickstart master init
use: Paste into Hermes after installing prerequisites and unzipping this handoff.
---

# Hermes Zenith Quickstart master init prompt

Initialize my Zenith Quickstart local Hermes operator setup from the unified handoff root.

Hard rules:
1. Use terminal and file tools. Terminal use is mandatory.
2. Do not use desktop computer-control tools. Do not enable or rely on `computer_use`.
3. Do not touch secrets, `.env`, OAuth tokens, auth files, local databases, or Hermes session files.
4. Do not import another operator's private vault, private goals, private memory, or private Hermes home.
5. Use `~/Zenith Quickstart Vault` as my local vault unless I explicitly provide another vault path.
6. Use `workspace/project` as the shared project collaboration lane.
7. Maps are ordinary notes under `notes/`; do not create a separate `maps/` folder.
8. Keep setup bounded and verifiable. Stop if a required tool or path is missing.

## 1. Confirm environment
Run: `pwd`, `date`, `hermes --version || true`, `hermes doctor || true`, `hermes tools list || true`, `node -v || true`, `pnpm -v || true`, `gh auth status || true`.
Verify terminal, file, skills, web/search, session_search if available, memory if available, todo if available, clarify. Confirm `computer_use` is not required and should remain disabled.

## 2. Read package
Find the root containing `README.md`, `hermes-init.md`, `vault-template/`, `hermes/`, `scripts/`, and `prompts/`. Read `README.md`, `setup/tool-preset.md`, and `docs/safety-rules.md`. Summarize the ontology in five bullets.

## 3. Create or verify local vault
Verify/create `~/Zenith Quickstart Vault/AGENTS.md`, `notes/projects.md`, `notes/initiatives.md`, `workspace/project/wiki/`, `workspace/project/handoff/ready-for-review/`, `workspace/project/handoff/from-review/`, `repos/`, and `.hermes/skills/`. Use `vault-template/` and `scripts/install-zenith-quickstart.sh` if needed. Do not invent another structure.

## 4. Install skills
Run `mkdir -p "$HOME/.hermes/skills" && cp -R hermes/skills/* "$HOME/.hermes/skills/" && hermes skills list || true`. Confirm the Zenith Quickstart operator skills are present.

## 5. Install sanitized local-vault plugin
Run `mkdir -p "$HOME/.hermes/plugins" && cp -R hermes/plugins/local-vault "$HOME/.hermes/plugins/local-vault" && hermes plugins enable local-vault || true && hermes plugins list || true`. Verify it contains only source/docs/skills and no `.env`, auth files, token files, `.db`, `__pycache__`, `.pyc`, registry scripts, or concrete project/client examples. Tell me to restart Hermes before expecting tools to appear.

## 6. Set up my self context
Read `context-templates/self/`. Interview me briefly, then create/update lightweight quickstart-specific files under `~/Zenith Quickstart Vault/self/`: identity.md, goals.md, methodology.md, SOUL.md, USER.md. Do not import anyone else's goals or private operating state.

## 7. Verify project repo if present
If a repo exists under `~/Zenith Quickstart Vault/repos/`, work inside it. Do not commit. Run `pwd`, `git status`, `git remote -v`, and relevant runtime version checks. Read repo docs/package scripts before checks. Ask before a large install. Tell me whether the remote appears to be a fork or upstream.

## 8. Final status log
Create/update `~/Zenith Quickstart Vault/notes/YYYY-MM-DD.md` with setup status: installed, needs manual action, restart needed, repo access, and next one action. End with working, missing/needs restart, safety caveats, next one action. Do not fabricate results.
