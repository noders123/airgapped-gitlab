#!/usr/bin/env bash
set -euo pipefail

directories=(
  config
  logs
  data
)

for dir in "${directories[@]}"; do
  mkdir -p "$dir"
done