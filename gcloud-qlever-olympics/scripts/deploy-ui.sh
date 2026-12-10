#!/usr/bin/env bash
# Deploy the QLever UI service (single Qlue-UI container, public/read-only).
# The browser sends SPARQL queries directly to the endpoint URL, so QLEVER_URL is
# the public URL of the engine service (qlever-olympics-test) — deploy that first.
#
#   export PROJECT_ID=my-gcp-project
#   ./scripts/deploy.sh        # engine first
#   ./scripts/deploy-ui.sh
set -euo pipefail

: "${PROJECT_ID:?Set PROJECT_ID first, e.g. export PROJECT_ID=my-gcp-project}"
REGION="${REGION:-europe-west4}"
REPO="${REPO:-qlever}"
SERVICE="${SERVICE:-qlever-olympics-ui}"
ENGINE_SERVICE="${ENGINE_SERVICE:-qlever-olympics-test}"
UI_IMAGE="${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO}/qlever-olympics-ui:latest"

# Pin the image by digest: `services replace` with the same :latest tag is a no-op
# (no new revision), so a rebuilt image would never roll out. With the digest the
# spec always changes and a new revision is created.
UI_DIGEST="$(gcloud artifacts docker images describe "${UI_IMAGE}" --format='value(imageSummary.digest)' 2>/dev/null || true)"
if [ -n "$UI_DIGEST" ]; then
  UI_IMAGE_REF="${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO}/qlever-olympics-ui@${UI_DIGEST}"
  echo "UI image digest: ${UI_DIGEST}"
else
  UI_IMAGE_REF="${UI_IMAGE}"
fi

ENGINE_URL="$(gcloud run services describe "$ENGINE_SERVICE" --region "$REGION" --format='value(status.url)' 2>/dev/null || true)"
if [ -z "$ENGINE_URL" ]; then
  echo "ERROR: engine service '${ENGINE_SERVICE}' not found in ${REGION} — deploy it first: bash scripts/deploy.sh" >&2
  exit 1
fi

cd "$(dirname "$0")/.."
sed -e "s|__UI_IMAGE__|${UI_IMAGE_REF}|g" -e "s|__QLEVER_URL__|${ENGINE_URL}|g" \
  service-ui.yaml > /tmp/service-ui.yaml
gcloud run services replace /tmp/service-ui.yaml --region "$REGION"

# Public access without an allUsers IAM binding (blocked by org policy
# iam.allowedPolicyMemberDomains); also ensure IAP is disabled.
gcloud run services update "$SERVICE" --region "$REGION" --no-iap --no-invoker-iam-check

URL="$(gcloud run services describe "$SERVICE" --region "$REGION" --format='value(status.url)')"
echo "UI service deployed (PUBLIC, read-only): ${SERVICE}"
echo "SPARQL endpoint used by the UI: ${ENGINE_URL}"
echo "Open in any browser: ${URL}"
