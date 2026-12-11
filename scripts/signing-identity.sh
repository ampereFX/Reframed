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

# The team ID xcodebuild matches against lives in the certificate OU field,
# not in the parenthetical of the common name.
team_from_cert() {
  identity="$1"
  [ -z "$identity" ] && return 0
  security find-certificate -c "$identity" -p 2>/dev/null \
    | openssl x509 -noout -subject 2>/dev/null \
    | sed -E 's|.*/OU=([^/]+).*|\1|'
}

case "$1" in
  identity)
    pick
    ;;
  type)
    pick | sed -E 's/:.*//'
    ;;
  team)
    team_from_cert "$(pick)"
    ;;
  *)
    echo "Usage: $0 [identity|team]" >&2
    exit 1
    ;;
esac