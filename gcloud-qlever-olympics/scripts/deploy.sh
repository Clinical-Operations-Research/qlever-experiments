#!/usr/bin/env bash
# Deploy the QLever engine image to Cloud Run as a standalone SPARQL endpoint.
#
#   export PROJECT_ID=my-gcp-project
#   ./scripts/deploy.sh
#
# Cloud Run injects $PORT (default 8080) into the container; start.sh passes it
# to qlever-server, so no --port flag is needed here.
#
# The service is PUBLIC and read-only: we disable the invoker IAM check with
# --no-invoker-iam-check (DRS-compatible — an allUsers binding would be blocked by
# org policy constraints/iam.allowedPolicyMemberDomains). It must be public
# because the Qlue-UI browser client sends SPARQL queries directly to this URL.
# QLever runs without an access token, so privileged operations (updates, cache
# clearing, settings) are disabled — the endpoint is effectively read-only.
set -euo pipefail

: "${PROJECT_ID:?Set PROJECT_ID first, e.g. export PROJECT_ID=my-gcp-project}"
REGION="${REGION:-europe-west4}"
REPO="${REPO:-qlever}"
SERVICE="${SERVICE:-qlever-olympics-test}"
IMAGE="${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO}/qlever-olympics:latest"

# Sized for the small Olympics test dataset (~1.8M triples, ~30 MB index):
# 2Gi RAM / 1 vCPU is plenty; min-instances 0 keeps the test env cheap when idle.
gcloud run deploy "$SERVICE" \
  --image "$IMAGE" \
  --region "$REGION" \
  --no-invoker-iam-check \
  --memory 2Gi \
  --cpu 1 \
  --concurrency 10 \
  --min-instances 0 \
  --max-instances 5 \
  --timeout 300 \
  --set-env-vars "NUM_THREADS=2,MEMORY_FOR_QUERIES=1G,CACHE_MAX_SIZE=512M,CACHE_MAX_SIZE_SINGLE_ENTRY=256M,QUERY_TIMEOUT=300s"

URL="$(gcloud run services describe "$SERVICE" --region "$REGION" --format='value(status.url)')"
echo "Deployed (PUBLIC, read-only): ${SERVICE}"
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
