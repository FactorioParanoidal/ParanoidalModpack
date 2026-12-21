#!/usr/bin/env bash
# Offline selector regressions. Use no repository state, credentials or GitHub APIs.
set -euo pipefail
cd "$(dirname "$0")/../.."
GITHUB_OUTPUT=/dev/null GITHUB_STEP_SUMMARY=/dev/null GITHUB_REPOSITORY=example/example
BEFORE=0123456789abcdef0123456789abcdef01234567 HEAD_SHA=0123456789abcdef0123456789abcdef01234567
GITHUB_EVENT_NAME=push GITHUB_REF_NAME=topic GITHUB_HEAD_REF=topic GITHUB_BASE_REF=master
runs=$'topic\tsuccess' REUSE_HEAD=false

gh() { printf '%s\n' "$reply"; }
git() {
  case "$1 $2" in
    '--no-lazy-fetch cat-file') [[ ${missing:-false} == false ]] ;;
    'diff --no-renames') printf '%s\0' "$file" ;;
    'diff --quiet') [[ ${different:-false} == false ]] ;;
    *) return 1 ;;
  esac
}

check() (
  local file=$1 expected=$2 reply=$runs
  # shellcheck source=../ci-scope.sh
  source .github/ci-scope.sh > /dev/null
  local actual="$tools $smoke $lint $catalog $lfs"
  if [[ $actual != "$expected" ]]; then
    echo "Unexpected selection for $GITHUB_EVENT_NAME $file: $actual (expected $expected)" >&2
    exit 1
  fi
)

# tools, smoke, lint, standalone catalogue, LFS
full='true true true false true'
check 'docs/guide.md' 'false false false false true'
check 'mods/a/file with spaces.lua' 'false true false false true'
check 'mods-metadata/!descriptions.json' 'false false false true true'
check '.fallout/tests/Checks.cs' 'true false false false true'
check '.github/workflows/ci-failure.yml' 'false false true false true'
check '.github/ci-scope.sh' "$full"
runs=$'topic\tcancelled\ntopic\tsuccess' check 'docs/guide.md' "$full"
runs=$'other\tsuccess' check 'docs/guide.md' "$full"
missing=true check 'docs/guide.md' "$full"
GITHUB_REF_NAME=master runs=$'master\tsuccess' check mods/a/info.json 'false false false true true'
GITHUB_EVENT_NAME=workflow_dispatch check manual "$full"
GITHUB_EVENT_NAME=pull_request
check fork "$full"
REUSE_HEAD=true
check same-tree 'false false false false false'
different=true check merged "$full"
runs=$'topic\tfailure' check unverified "$full"
