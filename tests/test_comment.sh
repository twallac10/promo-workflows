BOT='promo-bot[bot]'
MARK='<!-- promo:status tier=stg -->'

# The merged PR the commits/<sha>/pulls API returns for stg's release commit.
merged_pr() {
  export GH_COMMIT_PRS; GH_COMMIT_PRS=$(mktemp)
  echo '[{"number": 5, "html_url": "https://github.com/twallac10/promo-kyverno-policies/pull/5",
          "merged_at": "2026-12-01T00:00:00Z", "base": {"ref": "main"}}]' > "$GH_COMMIT_PRS"
}
# Comments on PR 5 (one page): comments_fixture <json array>
comments_fixture() { export GH_COMMENTS; GH_COMMENTS=$(mktemp); echo "$1" > "$GH_COMMENTS"; }
stg_change() {
  yq -i '(select(.kind=="HelmRelease") | .spec.values.probe) = "'"$2"'"' "$1/tiers/stg/release.yaml"
  git -C "$1" commit -qam "promote(stg): $2"; git -C "$1" push -q origin main
}
# Index of the gh call (1-based) matching <pattern>, for its saved body.
call_n() { grep -n "$1" "$GH_LOG" | head -1 | cut -d: -f1; }

test_comment_new_on_merged_pr() {
  use_gh_stub; d=$(app_repo); stg_change "$d" b; merged_pr
  sha=$(git -C "$d" rev-parse HEAD)
  out=$("$A/comment-pr.sh" "$d" twallac10/promo-kyverno-policies stg success "$BOT" "$(evidence)" \
    https://github.com/twallac10/promo-kyverno-policies/pull/7)
  echo "$out" | grep -qx 'pr=https://github.com/twallac10/promo-kyverno-policies/pull/5' || fail "output: $out"
  echo "$out" | grep -qx 'comment=https://github.com/twallac10/promo-kyverno-policies/pull/5#issuecomment-100' || fail "output: $out"
  grep -q "^api repos/twallac10/promo-kyverno-policies/commits/$sha/pulls" "$GH_LOG" || fail "PR not looked up by the release commit: $(cat "$GH_LOG")"
  n=$(call_n '^api -X POST repos/twallac10/promo-kyverno-policies/issues/5/comments')
  [ -n "$n" ] || fail "no comment posted: $(cat "$GH_LOG")"
  body=$(jq -r .body "$GH_LOG.body.$n")
  [ "$(head -1 <<<"$body")" = "$MARK" ] || fail "no marker: $body"
  grep -q '`stg`: success' <<<"$body" || fail "no status: $body"
  grep -q 'evidence body' <<<"$body" || fail "no evidence: $body"
  grep -q 'Promotion PR: https://github.com/twallac10/promo-kyverno-policies/pull/7' <<<"$body" || fail "no next step: $body"
}

test_comment_finds_release_commit_not_head() {
  # A later commit to another tier must not move the comment to its PR.
  use_gh_stub; d=$(app_repo); stg_change "$d" b; merged_pr
  sha=$(git -C "$d" rev-parse HEAD)
  new_dev_release "$d" v2
  "$A/comment-pr.sh" "$d" twallac10/promo-kyverno-policies stg success "$BOT" "$(evidence)" >/dev/null
  grep -q "^api repos/twallac10/promo-kyverno-policies/commits/$sha/pulls" "$GH_LOG" || fail "looked up the wrong commit: $(cat "$GH_LOG")"
}

test_comment_updates_own_marked_comment() {
  use_gh_stub; d=$(app_repo); stg_change "$d" b; merged_pr
  comments_fixture '[
    {"id": 11, "user": {"login": "someone"}, "body": "<!-- promo:status tier=stg -->\nplanted"},
    {"id": 12, "user": {"login": "promo-bot[bot]"}, "body": "<!-- promo:status tier=dev -->\nother tier"},
    {"id": 13, "user": {"login": "promo-bot[bot]"}, "body": "<!-- promo:status tier=stg -->\nold"}]'
  out=$("$A/comment-pr.sh" "$d" twallac10/promo-kyverno-policies stg failure "$BOT" "$(evidence)" "" "" \
    https://github.com/twallac10/promo-kyverno-policies/pull/7)
  echo "$out" | grep -qx 'comment=.*#issuecomment-13' || fail "output: $out"
  ! grep -q '^api -X POST .*/comments' "$GH_LOG" || fail "posted a second comment: $(cat "$GH_LOG")"
  n=$(call_n '^api -X PATCH repos/twallac10/promo-kyverno-policies/issues/comments/13')
  [ -n "$n" ] || fail "own stg comment not edited: $(cat "$GH_LOG")"
  body=$(jq -r .body "$GH_LOG.body.$n")
  grep -q '`stg`: \*\*failure\*\*' <<<"$body" || fail "no failure status: $body"
  grep -q 'Closed promotion PR: https://github.com/twallac10/promo-kyverno-policies/pull/7' <<<"$body" || fail "no closed PR: $body"
  ! grep -q 'Promotion PR:\|Revert PR:' <<<"$body" || fail "empty next steps listed: $body"
}

test_comment_skips_without_merged_pr() {
  use_gh_stub; d=$(app_repo); stg_change "$d" b
  export GH_COMMIT_PRS; GH_COMMIT_PRS=$(mktemp)
  echo '[{"number": 9, "html_url": "x", "merged_at": null, "base": {"ref": "main"}}]' > "$GH_COMMIT_PRS"
  out=$("$A/comment-pr.sh" "$d" twallac10/promo-kyverno-policies stg success "$BOT" "$(evidence)" 2>"$d.err")
  [ "$out" = "$(printf 'pr=\ncomment=')" ] || fail "output: $out"
  grep -qi 'no merged PR' "$d.err" || fail "no notice: $(cat "$d.err")"
  ! grep -q 'comments' "$GH_LOG" || fail "commented anyway: $(cat "$GH_LOG")"
}
