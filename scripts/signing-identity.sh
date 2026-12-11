#!/bin/sh

identities() {
  security find-identity -v -p codesigning 2>/dev/null | sed -nE 's/^[[:space:]]*[0-9)]+[[:space:]]+[0-9A-F]{40}[[:space:]]+"([^"]+)".*/\1/p'
}

pick() {
  all=$(identities)
  preferred=$(echo "$all" | grep -E '^(Apple Development|Mac Developer|Developer ID Application)' | head -1)
  if [ -n "$preferred" ]; then
    echo "$preferred"
  else
    echo "$all" | head -1
  fi
}

case "$1" in
  identity)
    pick
    ;;
  type)
    pick | sed -E 's/:.*//'
    ;;
  team)
    pick | sed -nE 's/.*\(([A-Z0-9]{10})\).*/\1/p'
    ;;
  *)
    echo "Usage: $0 [identity|team]" >&2
    exit 1
    ;;
esac