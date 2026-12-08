#!/usr/bin/env bash
# Deploy the QLever UI service: one Cloud Run service with two containers
# (Qlue-UI as ingress on $PORT, QLever engine as sidecar on localhost:7019).
#
#   export PROJECT_ID=my-gcp-project
#   ./scripts/deploy-ui.sh
set -euo pipefail

: "${PROJECT_ID:?Set PROJECT_ID first, e.g. export PROJECT_ID=my-gcp-project}"
REGION="${REGION:-europe-west4}"
REPO="${REPO:-qlever}"
SERVICE="${SERVICE:-qlever-olympics-ui}"
QLEVER_IMAGE="${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO}/qlever-olympics:latest"
UI_IMAGE="${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO}/qlever-olympics-ui:latest"

cd "$(dirname "$0")/.."
sed -e "s|__UI_IMAGE__|${UI_IMAGE}|g" -e "s|__QLEVER_IMAGE__|${QLEVER_IMAGE}|g" \
  service-ui.yaml > /tmp/service-ui.yaml
gcloud run services replace /tmp/service-ui.yaml --region "$REGION"

# The service is IAM-only (org policy blocks allUsers). A project-level
# roles/run.invoker is inherited by all services in the project, so usually
# nothing to do here. Only attempt a per-service grant when the account lacks
# the project-level role AND GRANT_SERVICE_INVOKER=true (setting service IAM
# needs run.admin / projectIamAdmin anyway).
ACCOUNT="$(gcloud config get-value account)"
if gcloud projects get-iam-policy "$PROJECT_ID" \
     --flatten='bindings[].members' \
     --filter='bindings.role=roles/run.invoker' \
     --format='value(bindings.members)' 2>/dev/null | grep -q "user:${ACCOUNT}"; then
  echo "${ACCOUNT} has roles/run.invoker at project level (inherited by ${SERVICE}); no per-service grant needed."
elif [ "${GRANT_SERVICE_INVOKER:-false}" = "true" ]; then
  if OUT="$(gcloud run services add-iam-policy-binding "$SERVICE" \
      --region="$REGION" \
      --member="user:${ACCOUNT}" \
      --role="roles/run.invoker" 2>&1)"; then
    echo "Granted roles/run.invoker on ${SERVICE} to ${ACCOUNT}"
  else
    echo "WARNING: could not grant run.invoker to ${ACCOUNT} (needs run.admin / projectIamAdmin):"
    echo "$OUT"
  fi
else
  echo "NOTE: ${ACCOUNT} has no project-level roles/run.invoker; calls to ${SERVICE} may 403."
  echo "      Grant it at project level, or rerun with GRANT_SERVICE_INVOKER=true for a per-service grant."
fi

URL="$(gcloud run services describe "$SERVICE" --region "$REGION" --format='value(status.url)')"
echo "UI service deployed: ${SERVICE}"
echo "URL (IAM-protected): ${URL}"
echo "Local browser access: bash scripts/ui-local.sh   # then open http://localhost:8080"
