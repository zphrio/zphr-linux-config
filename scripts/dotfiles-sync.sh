#!/bin/bash
set -euo pipefail

REPO="$HOME/zphr-linux-config"
STASHED=false

cleanup() {
    local exit_code=$?
    if [ $exit_code -ne 0 ]; then
        git -C "$REPO" rebase --abort 2>/dev/null || true
        $STASHED && git -C "$REPO" stash pop 2>/dev/null || true
        notify-send -u critical "Dotfiles sync failed" \
            "Check ~/zphr-linux-config manually"
    fi
}
trap cleanup EXIT

cd "$REPO"

CURRENT_BRANCH=$(git symbolic-ref --quiet --short HEAD || true)
if [ "$CURRENT_BRANCH" != "main" ]; then
    notify-send -u critical "Dotfiles sync skipped" \
        "Repo is on '${CURRENT_BRANCH:-detached HEAD}', not main — switch back to main"
    exit 1
fi

git fetch origin main

LOCAL=$(git rev-parse HEAD)
REMOTE=$(git rev-parse origin/main)
if [ "$LOCAL" = "$REMOTE" ]; then
    exit 0
fi

if ! git diff --quiet || ! git diff --cached --quiet; then
    git stash push -m "dotfiles-sync auto-stash"
    STASHED=true
fi

git rebase origin/main

if $STASHED; then
    STASHED=false  # prevent cleanup from double-popping
    if ! git stash pop; then
        notify-send -u critical "Dotfiles sync" "Stash pop conflict — resolve manually"
        exit 1
    fi
fi

# Restow only packages that got new files
NEW_FILES=$(git diff --diff-filter=A --name-only "$LOCAL" HEAD)
if [ -n "$NEW_FILES" ]; then
    for pkg in $(echo "$NEW_FILES" | cut -d/ -f1 | sort -u); do
        if [ -d "$pkg" ] && ! stow --restow "$pkg"; then
            notify-send -u critical "Dotfiles sync" "stow --restow $pkg failed"
        fi
    done
fi
