#!/bin/bash
# main.sh — run all numbered R scripts in code/ in sequence

for script in code/[0-9]*.R; do
    R --no-save --no-restore < "$script" > "${script%.R}.Rout" 2>&1
done
