#!/usr/bin/env bash
set -euo pipefail

if [[ $# -eq 0 ]]; then
  echo "usage: check-no-secrets.sh <file>..." >&2
  exit 2
fi

status=0
for f in "$@"; do
  if grep -E 'GOCSPX-[A-Za-z0-9_-]{20,}' "$f" >/dev/null; then
    echo "$f: google oauth secret pattern detected" >&2
    status=1
  fi
  if grep -E 'ory_(pat|api)_[A-Za-z0-9]{32,}' "$f" >/dev/null; then
    echo "$f: ory api key pattern detected" >&2
    status=1
  fi
done
exit $status
