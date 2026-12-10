#!/bin/sh
# Chats with Nova in this terminal (Linux/macOS). Needs luajit (apt-get install luajit, or brew install luajit).
# Usage: sh nova.sh [pack]   pack: nova_llm (default), nova_llm_lite, nova_llm_max or a joke version (e.g. nova_cat)
D=$(cd "$(dirname "$0")" && pwd)
cd "$D" && exec luajit "$D/llm/nova_cli.lua" "${1:-nova_llm}"
