#!/usr/bin/env bash

set -euo pipefail

missing_substituter() {
  echo "missing substituter: $1" >&2
  exit 1
}

substituters="$(nix config show substituters)"
read -r -a configured <<<"$substituters"
read -r -a public_substituters <<<"$NIX_EXTRA_SUBSTITUTERS"

for expected in https://cache.nixos.org "${public_substituters[@]}"; do
  base=${expected%%\?*}
  query=${expected#"$base"}
  for url in "${configured[@]}"; do
    if [[ $url == "${base%/}$query" || $url == "${base%/}/$query" ]]; then
      continue 2
    fi
  done
  missing_substituter "$expected"
done

for url in "${configured[@]}"; do
  if [[ $url =~ ^http://127\.0\.0\.1:[0-9]+/?(\?.*)?$ ]]; then
    exit 0
  fi
done
missing_substituter http://127.0.0.1:
