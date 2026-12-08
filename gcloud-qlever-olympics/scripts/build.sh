#!/usr/bin/env bash
# Build the QLever index + both container images and push them to Artifact Registry.
#
#   export PROJECT_ID=my-gcp-project
#   ./scripts/build.sh
set -euo pipefail

: "${PROJECT_ID:?Set PROJECT_ID first, e.g. export PROJECT_ID=my-gcp-project}"
REGION="${REGION:-europe-west4}"
REPO="${REPO:-qlever}"
IMAGE="${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO}/qlever-olympics:latest"
UI_IMAGE="${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO}/qlever-olympics-ui:latest"

cd "$(dirname "$0")/.."   # build context is the repo root

# Run the build as the Cloud Build service account (PROJECT_NUMBER@cloudbuild.
# gserviceaccount.com). Its roles/cloudbuild.builds.builder includes
# artifactregistry.dockerimages.*, so it can push to Artifact Registry in the
# same project without extra grants. We must pass it explicitly: under some org
# policies the default build SA is the legacy Compute Engine SA, which has no
# project roles at all. Set USE_CLOUDBUILD_SA=false to use the default instead.
PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"
CB_SA="${PROJECT_NUMBER}@cloudbuild.gserviceaccount.com"
SA_ARGS=()
if [ "${USE_CLOUDBUILD_SA:-true}" = "true" ] && gcloud iam service-accounts describe "$CB_SA" >/dev/null 2>&1; then
  SA_ARGS=(--service-account="projects/${PROJECT_ID}/serviceAccounts/${CB_SA}")
  echo "Using Cloud Build service account: ${CB_SA}"
else
  echo "Using the default build SA."
fi

# --gcs-source-staging-dir / --gcs-log-dir: keep build source and logs in the
# EU bucket created by setup.sh; without these Cloud Build falls back to the
# 'us' multi-region and fails with 412 under constraints/gcp.resourceLocations.
gcloud builds submit \
  --config cloudbuild.yaml \
  --region "$REGION" \
  --gcs-source-staging-dir "gs://${PROJECT_ID}_cloudbuild/source" \
  --gcs-log-dir "gs://${PROJECT_ID}_cloudbuild/logs" \
  --substitutions "_IMAGE=${IMAGE},_UI_IMAGE=${UI_IMAGE}" \
  "${SA_ARGS[@]}" \
  .

echo "Built and pushed:"
echo "  engine: ${IMAGE}"
echo "  ui:     ${UI_IMAGE}"
