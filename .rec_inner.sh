#!/usr/bin/env bash
stty rows 34 cols 120 2>/dev/null || true
asciinema rec sesion.cast --overwrite -c 'bash .rec_claude.sh'
