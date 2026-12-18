W=$ROOT/.github/workflows/promote.yaml
ACT=$ROOT/actions/promote/action.yml

test_no_payload_interpolation() {
  # client_payload is attacker-controlled: it reaches scripts only as a file.
  for f in "$W" "$ACT"; do
    [ -f "$f" ] || fail "missing $f"
    bad=$(yq '.. | select(has("run")) | .run' "$f" | grep -n 'github\.event\.client_payload' || true)
    [ -z "$bad" ] || fail "$f: run block uses client_payload: $bad"
    bad=$(yq '.. | select(has("run")) | .run' "$f" | grep -n '\${{' || true)
    [ -z "$bad" ] || fail "$f: run block interpolates an expression (use env): $bad"
  done
}

test_workflow_wiring() {
  step_if() { yq ".runs.steps[] | select(.id == \"$1\") | .if" "$ACT"; }
  for id in deploy open-pr revert; do
    step_if $id | grep -q "steps.verify.outputs.status == 'ok'" || fail "$id must require a verified event"
  done
  step_if close-promotion | grep -q "steps.verify.outputs.status == 'ok'" || fail "close-promotion must require a verified event"
  step_if close-promotion | grep -q "steps.parse.outputs.outcome == 'failure'" || fail "close-promotion on failure only"
  step_if close-promotion | grep -q "steps.tier.outputs.next != ''" || fail "close-promotion needs a next tier"
  step_if open-pr | grep -q "steps.parse.outputs.outcome == 'success'" || fail "open-pr on success only"
  step_if open-pr | grep -q "steps.tier.outputs.next != ''" || fail "open-pr needs a next tier"
  step_if revert | grep -q "steps.parse.outputs.outcome == 'failure'" || fail "revert on failure only"
  step_if revert | grep -q "steps.tier.outputs.on_failure == 'rollback'" || fail "revert only in rollback tiers"
  step_if revert | grep -q "steps.parse.outputs.upgrade == 'true'" || fail "revert only after a failed upgrade (nothing to roll back after a first install)"
  step_if comment | grep -q "steps.verify.outputs.status == 'ok'" || fail "comment must require a verified event"
  [ "$(yq '.runs.steps[] | select(.id == "comment") | .["continue-on-error"]' "$ACT")" = true ] || fail "comment must never fail the event"
  last=$(yq '[.runs.steps[] | select(.id != "summary")] | .[-1].id' "$ACT")
  [ "$last" = comment ] || fail "comment must run after the PR steps it links (last before summary), not $last"
  # The sender check runs, unconditionally, before anything trusts the event.
  ids=$(yq '[.runs.steps[].id] | join(" ")' "$ACT")
  case " $ids " in *" tier sender verify "*) ;; *) fail "sender must run between tier and verify: $ids";; esac
  [ "$(yq '.runs.steps[] | select(.id == "sender") | (has("if") or has("continue-on-error"))' "$ACT")" = false ] || fail "sender must always gate"
  uses=$(yq '.jobs.promote.steps[] | select(.uses | test("actions/promote")) | .uses' "$W")
  [ "$uses" = "twallac10/promo-workflows/actions/promote@v$(cat "$ROOT/VERSION")" ] || fail "action pin $uses != v$(cat "$ROOT/VERSION")"
  [ "$(yq '.jobs.promote.concurrency["cancel-in-progress"]' "$W")" = false ] || fail "concurrency must queue, not cancel"
  yq '.jobs.promote.concurrency.group' "$W" | grep -q 'client_payload.metadata.tier' || fail "concurrency per app and tier"
}
