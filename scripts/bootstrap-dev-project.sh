#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCHEMA="$REPO_ROOT/scripts/identity-schema.json"
ENV_FILE="$REPO_ROOT/.env"
DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) DRY_RUN=1; shift ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
done

run() {
  if [[ $DRY_RUN -eq 1 ]]; then
    echo "[dry-run] $*"
  else
    "$@"
  fi
}

# Load existing .env if present (so re-runs reuse the same project).
if [[ -f "$ENV_FILE" ]]; then
  # shellcheck disable=SC1090
  set -a; . "$ENV_FILE"; set +a
fi

if [[ -z "${ORY_PROJECT_ID:-}" ]]; then
  echo "Creating new Ory dev project..."
  run ory create project --name "kratos-native-samples-dev" --format json > /tmp/ory-project.json
  if [[ $DRY_RUN -eq 0 ]]; then
    PROJECT_ID="$(jq -r '.id' /tmp/ory-project.json)"
    SDK_URL="$(jq -r '.endpoints.api' /tmp/ory-project.json)"
    echo "ORY_PROJECT_ID=$PROJECT_ID"
    echo "ORY_SDK_URL=$SDK_URL"
    echo "→ add these to $ENV_FILE"
  else
    PROJECT_ID="<new-project-id>"
  fi
else
  echo "Reusing project $ORY_PROJECT_ID"
  PROJECT_ID="$ORY_PROJECT_ID"
fi

echo "Patching identity schema..."
SCHEMA_B64="$(base64 < "$SCHEMA" | tr -d '\n')"
PATCH=$(cat <<JSONEOF
[
  {"op": "replace", "path": "/identity/default_schema_id", "value": "default"},
  {"op": "replace", "path": "/identity/schemas",
    "value": [{"id": "default", "url": "base64://$SCHEMA_B64"}]},
  {"op": "replace", "path": "/selfservice/methods/password/enabled", "value": true},
  {"op": "replace", "path": "/selfservice/methods/profile/enabled", "value": true},
  {"op": "replace", "path": "/selfservice/methods/oidc/enabled",     "value": true},
  {"op": "replace", "path": "/selfservice/methods/code/enabled",     "value": true}
]
JSONEOF
)

run ory patch identity-config "$PROJECT_ID" --add "$PATCH"

echo "Done. Next: add Google OIDC provider via console or run with milestone 2 patches."
