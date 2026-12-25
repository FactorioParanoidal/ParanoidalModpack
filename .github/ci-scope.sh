#!/usr/bin/env bash
# Sparse checkout: use Git trees, not a path-limited API list or the working files.
set -euo pipefail

passed_push() {
  local sha=$1 branch=$2 runs name conclusion
  [[ $sha =~ ^[0-9a-f]{40}$ && $sha != 0000000000000000000000000000000000000000 ]] || return 1
  git --no-lazy-fetch cat-file -e "$sha^{commit}" 2>/dev/null || return 1
  runs=$(gh api "repos/$GITHUB_REPOSITORY/actions/workflows/launchability.yml/runs?event=push&head_sha=$sha" \
    --jq '.workflow_runs[] | [.head_branch, .conclusion] | @tsv') || return 1
  # Only the newest matching run counts. A pending, cancelled or failed run is not proof.
  while IFS=$'\t' read -r name conclusion; do
    if [[ $name == "$branch" ]]; then [[ $conclusion == success ]]; return; fi
  done <<< "$runs"
  return 1
}

tools=true smoke=true lint=true catalog=true lfs=true
if [[ $GITHUB_EVENT_NAME == push ]] && passed_push "${BEFORE:-}" "$GITHUB_REF_NAME"; then
  changes=$(mktemp)
  trap 'rm -f -- "$changes"' EXIT
  if git diff --no-renames --name-only -z "$BEFORE" HEAD -- > "$changes"; then
    tools=false smoke=false lint=false catalog=false
    while IFS= read -r -d '' path; do
      case "$path" in
        docs/*|README.md|crowdin.yml|.github/dependabot.yml|.fallout/*.md) ;;
        mods-metadata/'!descriptions.json') catalog=true ;;
        mods-metadata/*) ;; # Provenance has a separate PR job.
        mods/*) smoke=true ;;
        .fallout/tests/*) tools=true ;;
        .github/workflows/launchability.yml|.github/workflows/lfs-check.yml|.github/ci-scope.sh) lint=true tools=true smoke=true ;;
        .github/*) lint=true ;;
        *) tools=true smoke=true ;;
      esac
    done < "$changes"
  fi
elif [[ $GITHUB_EVENT_NAME == pull_request ]]; then
  if [[ ${REUSE_HEAD:-} == true ]] && passed_push "$HEAD_SHA" "$GITHUB_HEAD_REF" &&
      git diff --quiet --no-renames "$HEAD_SHA" HEAD --; then
    # An internal PR may reuse the push only for the identical merge tree.
    lfs=false tools=false smoke=false lint=false catalog=false
    echo "Reusing successful push $HEAD_SHA: identical merge tree" >> "$GITHUB_STEP_SUMMARY"
  elif [[ $GITHUB_BASE_REF != master && $GITHUB_BASE_REF != pre_release_2.1 ]]; then
    tools=false smoke=false catalog=false
  fi
fi
if [[ $GITHUB_EVENT_NAME == push && $GITHUB_REF_NAME == master ]]; then
  if [[ $smoke == true ]]; then catalog=true; fi
  smoke=false
fi
# Smoke validates the catalogue on the same inventory. Only request a standalone check otherwise.
if [[ $smoke == true ]]; then catalog=false; fi
printf 'tools=%s\nsmoke=%s\nlint=%s\ncatalog=%s\nlfs=%s\n' "$tools" "$smoke" "$lint" "$catalog" "$lfs" | tee -a "$GITHUB_OUTPUT"
