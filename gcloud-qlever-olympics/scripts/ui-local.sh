#!/usr/bin/env bash
# Open the QLever UI in a local browser via an authenticated proxy.
# The proxy attaches the identity token of the active gcloud account
# (your Google account), so Cloud Run IAM is satisfied automatically.
#
#   export PROJECT_ID=my-gcp-project   # not strictly needed, gcloud config is used
#   ./scripts/ui-local.sh               # then open http://localhost:8080
set -euo pipefail

REGION="${REGION:-europe-west4}"
SERVICE="${SERVICE:-qlever-olympics-ui}"
PORT="${PORT:-8080}"

echo "Proxying ${SERVICE} to http://localhost:${PORT}"
echo "Authenticating as: $(gcloud config get-value account)"
echo "Open http://localhost:${PORT} in your browser. Ctrl+C to stop."
exec gcloud run services proxy "$SERVICE" --region "$REGION" --port "$PORT"
