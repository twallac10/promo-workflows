#!/usr/bin/env bash
# Write the tier's status back to the merged PR that put its current release on
# main: the last first-parent commit on the verified checkout (HEAD) that
# changed tiers/<tier>/release.yaml. One comment per tier per PR, found by a
# hidden marker and edited in place, so retests and later events update it
# rather than pile up. Only the bot's own comments are edited. Commits with no
# merged PR (a direct push) get nothing. Prints pr=<url or empty> and
# comment=<url or empty>.
# Usage: comment-pr.sh <app-repo-dir> <owner/repo> <tier> <success|failure> <bot-login>
#          <evidence-markdown-file> [promotion-pr] [revert-pr] [closed-pr]
set -euo pipefail
dir=$1 repo=$2 tier=$3 outcome=$4 bot=$5 evidence=$6
promotion=${7:-} revert=${8:-} closed=${9:-}
cd "$dir"
none() { echo "pr="; echo "comment="; exit 0; }

sha=$(git log -1 --first-parent --format=%H HEAD -- "tiers/$tier/release.yaml")
[ -n "$sha" ] || { echo "no commit on main changed tiers/$tier/release.yaml" >&2; none; }
pr=$(gh api "repos/$repo/commits/$sha/pulls" |
  jq -c '[.[] | select(.merged_at != null and .base.ref == "main")] | .[0] // empty')
[ -n "$pr" ] || { echo "$sha has no merged PR (direct push?); nothing to comment on" >&2; none; }
number=$(jq -r .number <<<"$pr")
pr_url=$(jq -r .html_url <<<"$pr")

marker="<!-- promo:status tier=$tier -->"
body=$(mktemp)
{
  echo "$marker"
  if [ "$outcome" = success ]; then
    echo "### \`$tier\`: success"
  else
    echo "### \`$tier\`: **failure**"
  fi
  echo
  echo "Release from this PR, reported by the promote workflow. Updated $(date -u +%Y-%m-%dT%H:%M:%SZ)."
  echo
  cat "$evidence"
  if [ -n "$promotion$revert$closed" ]; then
    echo
    echo "**Next**"
    [ -z "$promotion" ] || echo "- Promotion PR: $promotion"
    [ -z "$revert" ] || echo "- Revert PR: $revert"
    [ -z "$closed" ] || echo "- Closed promotion PR: $closed"
  fi
} > "$body"

existing=$(gh api --paginate "repos/$repo/issues/$number/comments" |
  jq -rs --arg bot "$bot" --arg m "$marker" \
    'add // [] | map(select(.user.login == $bot and (.body | startswith($m)))) | last | .id // empty')
if [ -n "$existing" ]; then
  url=$(jq -Rs '{body: .}' "$body" | gh api -X PATCH "repos/$repo/issues/comments/$existing" --input - | jq -r .html_url)
else
  url=$(jq -Rs '{body: .}' "$body" | gh api -X POST "repos/$repo/issues/$number/comments" --input - | jq -r .html_url)
fi
echo "pr=$pr_url"
echo "comment=$url"
