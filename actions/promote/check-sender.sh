#!/usr/bin/env bash
# Only the tier's own dispatch App may speak for a tier. GitHub sets the event's
# sender (not the payload), so a token from dev's App (promo-dispatch-dev[bot])
# can't claim a stg or prd result, and a PAT (a User sender) can't either.
# <app-slug> is the tier's dispatchApp from tiers.yaml (next-tier.sh).
# Prints sender=<login>.
# Usage: check-sender.sh <event.json> <app-slug>
set -euo pipefail
ev=$1 slug=$2
[[ $slug =~ ^[a-z0-9][a-z0-9-]{0,33}$ ]] || { echo "bad dispatch App slug '$slug' in tiers.yaml" >&2; exit 1; }
login=$(jq -r '.sender.login // "" | strings' "$ev")
type=$(jq -r '.sender.type // "" | strings' "$ev")
if [ "$type" != Bot ] || [ "$login" != "${slug}[bot]" ]; then
  echo "rejected event: sent by '$login' ($type), not this tier's dispatch App ${slug}[bot]" >&2
  exit 1
fi
echo "sender=$login"
