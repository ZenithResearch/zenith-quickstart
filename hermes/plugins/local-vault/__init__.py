"""Sanitized local-vault Hermes plugin registration."""
from __future__ import annotations
from pathlib import Path
from . import schemas, tools

def register(ctx):
    ctx.register_tool(name="local_vault_daily_note_log", toolset="local-vault", schema=schemas.LOCAL_VAULT_DAILY_NOTE_LOG, handler=tools.local_vault_daily_note_log, description="Append a local vault daily-note Log row and optional Notes Created entry.")
    ctx.register_tool(name="local_vault_daily_todo", toolset="local-vault", schema=schemas.LOCAL_VAULT_DAILY_TODO, handler=tools.local_vault_daily_todo, description="Add an artifact-linked checkbox To Do to a local vault daily note.")
    skills_dir=Path(__file__).parent/"skills"
    for child in sorted(skills_dir.iterdir() if skills_dir.exists() else []):
        skill_md=child/"SKILL.md"
        if child.is_dir() and skill_md.exists(): ctx.register_skill(child.name, skill_md)
