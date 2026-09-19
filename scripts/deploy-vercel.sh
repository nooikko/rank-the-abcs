#!/usr/bin/env bash
set -euo pipefail
: "${VERCEL_TOKEN:?Configure an environment-scoped CI deployment token}"
: "${VERCEL_ORG_ID:?Configure the existing Vercel team}"
: "${VERCEL_PROJECT_ID:?Configure the existing Vercel project}"
target="${1:?Expected production or preview}"
case "$target" in
  production)
    [[ "${CI_PIPELINE_SOURCE:-}" == push && "${CI_COMMIT_BRANCH:-}" == "$CI_DEFAULT_BRANCH" && "${CI_COMMIT_REF_PROTECTED:-}" == true ]] || exit 1
    branch="$CI_COMMIT_BRANCH"
    args=(--prod)
    ;;
  preview)
    [[ "${CI_PIPELINE_SOURCE:-}" == merge_request_event && "$CI_MERGE_REQUEST_SOURCE_PROJECT_ID" == "$CI_PROJECT_ID" ]] || exit 1
    branch="$CI_MERGE_REQUEST_SOURCE_BRANCH_NAME"
    args=()
    ;;
  *) exit 1 ;;
esac
[[ "$branch" != stash/* ]] || exit 1
assert_current_head() {
  local current
  current=$(git ls-remote --exit-code origin "refs/heads/$branch" | cut -f1)
  [[ "$current" == "$CI_COMMIT_SHA" ]] || { echo "Refusing an outdated deployment." >&2; exit 1; }
}
assert_current_head
npm install --global vercel@59.23.2
vercel pull --yes --environment="$target" --git-branch="$branch" --token="$VERCEL_TOKEN"
pnpm install --frozen-lockfile
vercel build "${args[@]}" --token="$VERCEL_TOKEN"
assert_current_head
vercel deploy --prebuilt "${args[@]}" --token="$VERCEL_TOKEN" \
  --meta gitlabDeployment=1 --meta "gitlabCommitRef=$branch" --meta "gitlabCommitSha=$CI_COMMIT_SHA" > deployment-url.txt
url=$(tail -n 1 deployment-url.txt)
[[ "$url" == https://* ]] || { echo "Missing deployment URL" >&2; exit 1; }
printf 'DEPLOYMENT_URL=%s\n' "$url" > deployment.env
echo "Deployed: $url"
