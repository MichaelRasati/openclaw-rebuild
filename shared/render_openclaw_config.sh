#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/lib.sh"
load_project_env

require_cmd jq

OPENCLAW_HOME="${OPENCLAW_HOME:-$HOME/.openclaw}"
OPENCLAW_CONFIG_PATH="${OPENCLAW_CONFIG_PATH:-$OPENCLAW_HOME/openclaw.json}"
OPENCLAW_GATEWAY_PORT="${OPENCLAW_GATEWAY_PORT:-18789}"
OPENCLAW_BROWSER_PORT="${OPENCLAW_BROWSER_PORT:-18800}"
DOCSVC_PORT="${DOCSVC_PORT:-7777}"
MAIN_WORKSPACE="${MAIN_WORKSPACE:-$OPENCLAW_HOME/workspace}"
DOCS_WORKSPACE="${DOCS_WORKSPACE:-$OPENCLAW_HOME/workspace-docs}"

MAIN_AGENT_MODEL="${MAIN_AGENT_MODEL:-openrouter/stepfun/step-3.5-flash:free}"
DOCS_AGENT_MODEL="${DOCS_AGENT_MODEL:-openrouter/stepfun/step-3.5-flash:free}"
HEARTBEAT_MODEL="${HEARTBEAT_MODEL:-or/stepfun/step-3.5-flash:free}"

TELEGRAM_ALLOW_FROM_JSON="${TELEGRAM_ALLOW_FROM_JSON:-[\"REPLACE_TELEGRAM_USER_ID\"]}"
DISCORD_ALLOW_FROM_JSON="${DISCORD_ALLOW_FROM_JSON:-[\"REPLACE_DISCORD_USER_ID\"]}"

json_array_or_die "$TELEGRAM_ALLOW_FROM_JSON" "TELEGRAM_ALLOW_FROM_JSON"
json_array_or_die "$DISCORD_ALLOW_FROM_JSON" "DISCORD_ALLOW_FROM_JSON"

ensure_dir "$(dirname "$OPENCLAW_CONFIG_PATH")"

cat >"$OPENCLAW_CONFIG_PATH" <<EOF
{
  "meta": {
    "generatedBy": "openclaw-rebuild",
    "generatedAt": "$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  },
  "gateway": {
    "port": $OPENCLAW_GATEWAY_PORT,
    "mode": "local",
    "bind": "loopback",
    "auth": {
      "mode": "token",
      "token": "\${OPENCLAW_GATEWAY_TOKEN}"
    },
    "tailscale": {
      "mode": "off",
      "resetOnExit": false
    },
    "nodes": {
      "denyCommands": ["node.update", "node.start", "node.stop"]
    }
  },
  "logging": {
    "level": "info"
  },
  "session": {
    "dmScope": "per-channel-peer"
  },
  "browser": {
    "headless": true,
    "noSandbox": true,
    "profiles": {
      "openclaw": {
        "cdpUrl": "http://127.0.0.1:$OPENCLAW_BROWSER_PORT",
        "color": "#FF4500"
      }
    }
  },
  "auth": {
    "profiles": {
      "openrouter:default": {
        "provider": "openrouter",
        "mode": "api_key"
      },
      "openai:default": {
        "provider": "openai",
        "mode": "api_key"
      },
      "openai-codex:default": {
        "provider": "openai-codex",
        "mode": "oauth"
      }
    }
  },
  "models": {
    "mode": "merge",
    "providers": {
      "or": {
        "baseUrl": "https://openrouter.ai/api/v1",
        "apiKey": "\${OPENROUTER_API_KEY}",
        "api": "openai-completions",
        "models": [
          {
            "id": "stepfun/step-3.5-flash:free",
            "name": "Step 3.5-Flash"
          }
        ]
      }
    }
  },
  "agents": {
    "defaults": {
      "model": {
        "primary": "$MAIN_AGENT_MODEL",
        "fallbacks": ["$MAIN_AGENT_MODEL", "openai-codex/gpt-5.3-codex"]
      },
      "models": {
        "or/stepfun/step-3.5-flash:free": {
          "alias": "Step 3.5-Flash"
        },
        "openai/gpt-5.1-codex": {
          "alias": "OpenAI GPT-5.1 Codex"
        },
        "openai-codex/gpt-5.3-codex": {
          "alias": "OpenAI Code GPT-5.3 Codex (OAuth)"
        }
      },
      "workspace": "$MAIN_WORKSPACE",
      "memorySearch": {
        "enabled": true,
        "extraPaths": ["USER.md", "IDENTITY.md", "HEARTBEAT.md", "MEMORY.md"],
        "provider": "openai",
        "remote": {
          "baseUrl": "https://openrouter.ai/api/v1",
          "apiKey": "\${OPENROUTER_API_KEY}"
        },
        "fallback": "openai",
        "model": "text-embedding-3-small",
        "sync": {
          "watch": true
        }
      },
      "compaction": {
        "mode": "safeguard",
        "reserveTokensFloor": 20000,
        "memoryFlush": {
          "enabled": true,
          "softThresholdTokens": 4000,
          "prompt": "Write any lasting notes to memory/YYYY-MM-DD.md or MEMORY.md as appropriate; reply with NO_REPLY if nothing to store.",
          "systemPrompt": "Session nearing compaction. Store durable memories now."
        }
      },
      "heartbeat": {
        "every": "2h",
        "activeHours": {
          "start": "08:00",
          "end": "20:00",
          "timezone": "America/Denver"
        },
        "model": "$HEARTBEAT_MODEL",
        "includeReasoning": false,
        "target": "telegram",
        "prompt": "Read HEARTBEAT.md if it exists (workspace context). Follow it strictly. Do not infer or repeat old tasks from prior chats."
      },
      "maxConcurrent": 1,
      "subagents": {
        "maxConcurrent": 1
      }
    },
    "list": [
      {
        "id": "main",
        "default": true,
        "tools": {
          "allow": ["group:plugins", "group:skills"],
          "elevated": {
            "enabled": true,
            "allowFrom": {
              "telegram": $TELEGRAM_ALLOW_FROM_JSON
            }
          }
        }
      },
      {
        "id": "docs",
        "workspace": "$DOCS_WORKSPACE",
        "model": {
          "primary": "$DOCS_AGENT_MODEL"
        },
        "tools": {
          "profile": "full",
          "allow": ["group:plugins"],
          "deny": [
            "group:openclaw",
            "group:runtime",
            "group:fs",
            "group:web",
            "group:automation",
            "group:nodes",
            "group:memory",
            "tts"
          ],
          "elevated": {
            "enabled": false
          }
        }
      }
    ]
  },
  "bindings": [
    { "agentId": "main", "match": { "channel": "telegram" } },
    { "agentId": "docs", "match": { "channel": "discord" } }
  ],
  "channels": {
    "defaults": {},
    "telegram": {
      "enabled": true,
      "commands": {
        "native": "auto",
        "nativeSkills": "auto"
      },
      "customCommands": [
        {
          "command": "current_context",
          "description": "Show loaded config files and size breakdown"
        },
        {
          "command": "heartbeat",
          "description": "Show current status, context size, token usage, and work in progress"
        },
        {
          "command": "gaming_leads",
          "description": "Discover and score gaming YouTube channels for short-form repurposing leads. Usage: /gaming-leads run|status <id> [set <field> <value>]|cleanup"
        }
      ],
      "dmPolicy": "allowlist",
      "botToken": "\${TELEGRAM_BOT_TOKEN}",
      "allowFrom": $TELEGRAM_ALLOW_FROM_JSON,
      "groupPolicy": "disabled",
      "streaming": "partial",
      "heartbeat": {
        "showOk": true
      }
    },
    "discord": {
      "enabled": true,
      "commands": {
        "native": false,
        "nativeSkills": false
      },
      "configWrites": false,
      "token": "\${DISCORD_BOT_TOKEN}",
      "groupPolicy": "allowlist",
      "streaming": "off",
      "dmPolicy": "allowlist",
      "allowFrom": $DISCORD_ALLOW_FROM_JSON,
      "dm": {
        "enabled": true,
        "groupEnabled": false
      },
      "guilds": {}
    }
  },
  "plugins": {
    "enabled": true,
    "allow": ["telegram", "discord", "memory-core", "docsearch"],
    "entries": {
      "telegram": { "enabled": true },
      "discord": { "enabled": true },
      "memory-core": { "enabled": true },
      "docsearch": {
        "enabled": true,
        "config": {
          "baseUrl": "http://127.0.0.1:$DOCSVC_PORT",
          "defaultK": 10
        }
      }
    }
  },
  "tools": {
    "elevated": {
      "enabled": true,
      "allowFrom": {
        "telegram": $TELEGRAM_ALLOW_FROM_JSON
      }
    },
    "exec": {
      "host": "gateway",
      "security": "full",
      "ask": "off"
    }
  },
  "messages": {
    "ackReactionScope": "group-mentions"
  },
  "commands": {
    "native": "auto",
    "nativeSkills": "auto",
    "restart": true,
    "ownerDisplay": "raw"
  }
}
EOF

chmod 600 "$OPENCLAW_CONFIG_PATH"
info "Rendered OpenClaw config at $OPENCLAW_CONFIG_PATH"
