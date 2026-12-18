# check-sender.sh and next-tier.sh's dispatch_app: only the tier's own App speaks for it.
sender_ev() { fixture_with failure ".sender = {\"login\": \"$1\", \"type\": \"$2\"}"; }

test_sender_accepts_tiers_app() {
  out=$("$A/check-sender.sh" "$(sender_ev 'promo-dispatch-stg[bot]' Bot)" promo-dispatch-stg) || fail "rejected own App"
  [ "$out" = 'sender=promo-dispatch-stg[bot]' ] || fail "output: $out"
}

test_sender_rejects_others() {
  for s in 'promo-dispatch-dev[bot]:Bot' 'twallac10:User' 'promo-dispatch-stg[bot]:User' 'promo-dispatch-stg:Bot' 'promo[bot]:Bot'; do
    f=$(sender_ev "${s%:*}" "${s##*:}")
    if err=$("$A/check-sender.sh" "$f" promo-dispatch-stg 2>&1); then fail "accepted sender $s"; fi
    echo "$err" | grep -q 'promo-dispatch-stg\[bot\]' || fail "error must name the expected App: $err"
  done
  # The fixtures have no sender at all.
  if "$A/check-sender.sh" "$FIX/failure.json" promo-dispatch-stg 2>/dev/null; then fail "accepted an event without a sender"; fi
  f=$(fixture_with failure '.sender = {"login": ["promo-dispatch-stg[bot]"], "type": "Bot"}')
  if "$A/check-sender.sh" "$f" promo-dispatch-stg 2>/dev/null; then fail "accepted a non-string login"; fi
}

test_sender_rejects_bad_slug() {
  f=$(sender_ev 'x[bot]' Bot)
  if "$A/check-sender.sh" "$f" 'x]|.*' 2>/dev/null; then fail "accepted a bad slug"; fi
}

test_next_tier_dispatch_app() {
  [ "$("$A/next-tier.sh" "$FIX/tiers.yaml" stg | sed -n 's/^dispatch_app=//p')" = promo-dispatch-stg ] || fail "default dispatch App"
  t=$(mktemp); yq '(.tiers[] | select(.name == "prd")).dispatchApp = "tw-promo-dispatch-prd"' "$FIX/tiers.yaml" > "$t"
  [ "$("$A/next-tier.sh" "$t" prd | sed -n 's/^dispatch_app=//p')" = tw-promo-dispatch-prd ] || fail "dispatchApp override"
  [ "$("$A/next-tier.sh" "$t" dev | sed -n 's/^dispatch_app=//p')" = promo-dispatch-dev ] || fail "override leaked to dev"
}
