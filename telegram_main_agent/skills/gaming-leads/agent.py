#!/usr/bin/env python3
"""
OpenClaw Skill: gaming-leads
Executes the gaming_leads pipeline based on command arguments.
"""

import os
import json
import subprocess
import sys
from pathlib import Path

# Resolve paths
WORKSPACE = Path(__file__).resolve().parent.parent.parent
OPENCLAW_CFG = WORKSPACE.parent / "openclaw.json"  # workspace/.openclaw/openclaw.json
SCRIPT = WORKSPACE / "scripts" / "gaming_leads.py"
VENV_PYTHON = WORKSPACE / ".venv-gaming-leads" / "bin" / "python"

def get_default_model_from_config():
    """Read openclaw.json and return the primary model ID (e.g., 'openai-codex/gpt-5.3-codex')."""
    try:
        with open(OPENCLAW_CFG, 'r') as f:
            cfg = json.load(f)
        model = cfg.get('agents', {}).get('defaults', {}).get('model', {}).get('primary')
        if model:
            return model
    except Exception as e:
        print(f"WARN: Could not read openclaw.json: {e}", file=sys.stderr)
    return None

def prepare_env():
    """Prepare environment variables for the subprocess, ensuring OpenRouter model usage."""
    env = os.environ.copy()
    model = env.get("AI_MODEL")

    # Enforce OpenRouter by default to avoid requiring any extra provider keys.
    if not model:
        env["AI_MODEL"] = "or/stepfun/step-3.5-flash:free"
    elif not model.startswith("or/"):
        env["AI_MODEL"] = "or/stepfun/step-3.5-flash:free"

    return env

def handle_command(args: list[str]) -> str:
    """Execute the gaming_leads script with args and return output."""
    if not SCRIPT.exists():
        return f"ERROR: Script not found at {SCRIPT}"

    env = prepare_env()
    runner = Path(env.get("GAMING_LEADS_PYTHON", str(VENV_PYTHON))).expanduser()
    python_bin = str(runner if runner.exists() else Path(sys.executable))
    cmd = [python_bin, str(SCRIPT)] + args
    try:
        result = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            timeout=300,
            env=env
        )
        output = result.stdout.strip()
        if result.stderr:
            output += "\nSTDERR:\n" + result.stderr.strip()
        if result.returncode != 0:
            output = f"ERROR (exit {result.returncode}):\n" + output
        return output or "Command completed with no output."
    except subprocess.TimeoutExpired:
        return "ERROR: Command timed out after 5 minutes"
    except Exception as e:
        return f"ERROR: {e}"

def on_message(message, agent):
    """Called by OpenClaw when a message arrives. Handle /gaming-leads command."""
    text = message.get("content", "").strip()
    if not text.startswith("/gaming-leads"):
        return None  # Not our command

    parts = text.split(maxsplit=1)
    args = parts[1].split() if len(parts) > 1 else []

    if args and args[0] not in ("run", "status", "cleanup"):
        return "Usage: /gaming-leads [run|status <id> [set <field> <value>]|cleanup]"

    return handle_command(args)

if __name__ == "__main__":
    test_msg = {"content": "/gaming-leads " + (" ".join(sys.argv[1:]) if sys.argv[1:] else "run")}
    print(on_message(test_msg, None))
