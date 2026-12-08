#!/usr/bin/env bash
# Deploy the QLever engine image to Cloud Run as a standalone SPARQL endpoint.
#
#   export PROJECT_ID=my-gcp-project
#   ./scripts/deploy.sh
#
# Cloud Run injects $PORT (default 8080) into the container; start.sh passes it
# to qlever-server, so no --port flag is needed here.
set -euo pipefail

: "${PROJECT_ID:?Set PROJECT_ID first, e.g. export PROJECT_ID=my-gcp-project}"
REGION="${REGION:-europe-west4}"
REPO="${REPO:-qlever}"
SERVICE="${SERVICE:-qlever-olympics-test}"
IMAGE="${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO}/qlever-olympics:latest"

# Access: default is IAM-only (--no-allow-unauthenticated) because org policy
# constraints/iam.allowedPolicyMemberDomains often blocks the allUsers binding
# that --allow-unauthenticated creates. Set ALLOW_UNAUTHENTICATED=true to make
# the endpoint public anyway (only works if that policy is not enforced).
# With IAM-only access, the invoking user gets roles/run.invoker below.
ALLOW_UNAUTH="${ALLOW_UNAUTHENTICATED:-false}"
if [ "$ALLOW_UNAUTH" = "true" ]; then
  AUTH_FLAG="--allow-unauthenticated"
else
  AUTH_FLAG="--no-allow-unauthenticated"
fi

# Sized for the small Olympics test dataset (~1.8M triples, ~30 MB index):
# 2Gi RAM / 1 vCPU is plenty; min-instances 0 keeps the test env cheap when idle.
gcloud run deploy "$SERVICE" \
  --image "$IMAGE" \
  --region "$REGION" \
  "$AUTH_FLAG" \
  --memory 2Gi \
  --cpu 1 \
  --concurrency 10 \
  --min-instances 0 \
  --max-instances 5 \
  --timeout 300 \
  --set-env-vars "NUM_THREADS=2,MEMORY_FOR_QUERIES=1G,CACHE_MAX_SIZE=512M,CACHE_MAX_SIZE_SINGLE_ENTRY=256M,QUERY_TIMEOUT=300s"

if [ "$ALLOW_UNAUTH" != "true" ]; then
  ACCOUNT="$(gcloud config get-value account)"
  # A project-level roles/run.invoker is inherited by ALL Cloud Run services in
  # the project, so a per-service grant is usually unnecessary. Only attempt it
  # when the account lacks the project-level role AND GRANT_SERVICE_INVOKER=true
  # (setting service IAM needs run.admin / projectIamAdmin anyway).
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
fi

URL="$(gcloud run services describe "$SERVICE" --region "$REGION" --format='value(status.url)')"
echo "Deployed: ${SERVICE}"
echo "SPARQL endpoint: ${URL}"
echo "Minimal web UI:  ${URL}/"

# Alternative for datasets too large to bake into the image: keep the index in a
# GCS bucket and mount it read-only at /data (Cloud Storage FUSE). Build the index
# locally (docker run ... qlever index) and upload it once:
#   gcloud storage buckets create "gs://${PROJECT_ID}-qlever-index" --location="${REGION}"
#   gcloud storage cp index/olympics.* "gs://${PROJECT_ID}-qlever-index/"
# then add to the deploy command above:
#   --add-volume name=index,volume-type=cloud-storage,bucket=${PROJECT_ID}-qlever-index,readonly=true \
#   --add-volume-mount volume=index,mount-path=/data \
#   --set-env-vars "INDEX_PREFIX=/data/olympics,..."
# Note: gcsfuse serves mmap'd files from a local cache (whole file on first mmap),
# so this works best for indexes up to a few GB.
