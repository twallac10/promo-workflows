# promo-workflows

Reusable workflows (`workflow_call`) for the promo demo app repos. Callers pin by tag (`VERSION`).

- `mirror.yaml`: mirror upstream chart into a wrapper, push to GHCR, open the first-tier PR.
- `promote.yaml`: on a Flux `repository_dispatch` event, check it came from the tier's own dispatch App
  (`dispatchApp` in the fleet's `tiers.yaml`, default `promo-dispatch-<tier>`), validate it, check it against `main`,
- `actions/guardrails`: composite action behind each app repo's `promotion-gate` check (PR classification, files,
  release, evidence, sources, gitleaks). Called from the app repo's `gate.yaml`.
  record a Deployment, and open the promotion PR (success) or the revert PR (failure in a
  rollback tier), then comment the tier's status on the merged PR that brought the release in
  (one comment per tier, edited in place). Logic lives in `actions/promote/*.sh`; `tests/run.sh` tests it.
