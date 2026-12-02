#!/usr/bin/env bash
# Delete sjg-io-preview-<n> workers whose PR GitHub confirms is closed.
#
# Safety net for preview.yml's cleanup job: PRs merged by Dependabot auto-merge
# are closed by GITHUB_TOKEN, which never triggers workflows, so their cleanup
# never runs.
#
# Env: CLOUDFLARE_API_TOKEN, CLOUDFLARE_ACCOUNT_ID, GH_TOKEN, REPO,
#      DRY_RUN (optional, "true" to only list).
set -euo pipefail

scripts=$(curl -fsS \
  -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" \
  "https://api.cloudflare.com/client/v4/accounts/$CLOUDFLARE_ACCOUNT_ID/workers/scripts" \
  | jq -r '.result[].id | select(test("^sjg-io-preview-[0-9]+$"))')

if [ -z "$scripts" ]; then
  echo "No preview workers found."
  exit 0
fi

for name in $scripts; do
  pr="${name##*-}"

  # Only a successful lookup that says "closed" justifies deletion. A failed
  # lookup (rate limit, outage, 404) says nothing about the PR, so leave the
  # worker alone and retry on the next sweep.
  if ! state=$(gh api "repos/$REPO/pulls/$pr" --jq .state); then
    echo "::warning::skip $name: could not look up PR #$pr"
    continue
  fi

  if [ "$state" != "closed" ]; then
    echo "keep   $name (PR #$pr $state)"
    continue
  fi

  if [ "${DRY_RUN:-false}" = "true" ]; then
    echo "would delete $name (PR #$pr closed)"
  else
    echo "delete $name (PR #$pr closed)"
    npx --yes wrangler@4 delete --name "$name" --force
  fi
done
