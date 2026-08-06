#!/usr/bin/env bash
claude -p "$(cat prompt.txt)" \
  --allowedTools \
    "Read" "Write" "Edit" "Glob" "Grep" "TodoWrite" \
    "Bash(git:*)" "Bash(gh:*)" "Bash(mkdir:*)" "Bash(ls:*)" \
    "Bash(cat:*)" "Bash(cp:*)" "Bash(mv:*)" "Bash(chmod:*)" \
    "Bash(sleep:*)" "Bash(curl:*)" "Bash(test:*)" "Bash(echo:*)"
