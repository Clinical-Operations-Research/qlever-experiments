#!/usr/bin/env bash
# One-time setup: enable the required APIs, create the Artifact Registry repo,
# the Cloud Build staging bucket (in an EU-allowed location) and the IAM grants
# the build needs.
#
#   export PROJECT_ID=my-gcp-project   # required
#   export REGION=europe-west4         # optional, default below
#   ./scripts/setup.sh
set -euo pipefail

: "${PROJECT_ID:?Set PROJECT_ID first, e.g. export PROJECT_ID=my-gcp-project}"
REGION="${REGION:-europe-west4}"
REPO="${REPO:-qlever}"

gcloud config set project "$PROJECT_ID"
gcloud services enable run.googleapis.com cloudbuild.googleapis.com artifactregistry.googleapis.com

if gcloud artifacts repositories describe "$REPO" --location="$REGION" >/dev/null 2>&1; then
  echo "Artifact Registry repo '${REPO}' in ${REGION} already exists"
else
  # The API can take a minute to propagate after `gcloud services enable`, so retry.
  for i in 1 2 3 4 5; do
    if gcloud artifacts repositories create "$REPO" \
        --repository-format=docker \
        --location="$REGION" \
        --description="Docker images for QLever on Cloud Run"; then
      break
    fi
    echo "Repo creation attempt ${i} failed, retrying in 15s (API propagation?)..."
    [ "$i" -eq 5 ] && exit 1
    sleep 15
  done
fi

# Cloud Build stages source code in a GCS bucket. By default it creates
# gs://<PROJECT_ID>_cloudbuild in the 'us' multi-region, which org policies
# like constraints/gcp.resourceLocations (EU-only) reject with HTTP 412.
# Pre-create that bucket in the allowed region instead.
CB_BUCKET="gs://${PROJECT_ID}_cloudbuild"
if ! gcloud storage buckets describe "$CB_BUCKET" >/dev/null 2>&1; then
  gcloud storage buckets create "$CB_BUCKET" --location="$REGION" --project="$PROJECT_ID"
fi

PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"

# The service account that runs the build must be able to read the staged
# source (and write logs) in that bucket, and must pass the bucket access
# check (storage.buckets.get). roles/storage.objectAdmin is NOT enough for
# that; roles/storage.legacyBucketWriter is what Cloud Build itself grants.
# Grant it to every candidate build SA: the Cloud Build SA (used via
# --service-account in build.sh) and the legacy default Compute Engine SA.
for SA in "${PROJECT_NUMBER}@cloudbuild.gserviceaccount.com" "${PROJECT_NUMBER}-compute@developer.gserviceaccount.com"; do
  if OUT="$(gcloud storage buckets add-iam-policy-binding "$CB_BUCKET" \
      --member="serviceAccount:${SA}" \
      --role="roles/storage.legacyBucketWriter" \
      --project="$PROJECT_ID" 2>&1)"; then
    echo "Granted ${SA} roles/storage.legacyBucketWriter on ${CB_BUCKET}"
  else
    echo "WARNING: could not grant ${SA} on ${CB_BUCKET}:"
    echo "$OUT"
  fi
done

# AR push rights for the build SA. roles/cloudbuild.builds.builder covers
# pulling base images (artifactregistry.dockerimages.get/list) but NOT pushing
# (artifactregistry.repositories.uploadArtifacts lives in
# roles/artifactregistry.writer). Setting IAM on the repo or project needs
# more rights than roles/editor has, so this step may require a project admin.
# Grant to every SA a build could run as, so it works regardless of which one
# gcloud picks.
for SA in "${PROJECT_NUMBER}@cloudbuild.gserviceaccount.com" \
          "${PROJECT_NUMBER}-compute@developer.gserviceaccount.com" \
          "qlever-build@${PROJECT_ID}.iam.gserviceaccount.com"; do
  if OUT="$(gcloud artifacts repositories add-iam-policy-binding "$REPO" --location="$REGION" \
      --member="serviceAccount:${SA}" --role="roles/artifactregistry.writer" 2>&1)"; then
    echo "Granted roles/artifactregistry.writer on repo ${REPO} to ${SA}"
  else
    echo "WARNING: could not grant AR writer on repo ${REPO} to ${SA}:"
    echo "$OUT"
    echo "Ask a project Owner / IAM admin to run once:"
    echo "  gcloud artifacts repositories add-iam-policy-binding ${REPO} --location=${REGION} \\"
    echo "    --member=serviceAccount:${SA} --role=roles/artifactregistry.writer"
  fi
done

# Show the resulting policy so a missing binding is visible, and give IAM a
# moment to propagate before the first build runs.
echo "--- IAM policy of ${CB_BUCKET}:"
gcloud storage buckets get-iam-policy "$CB_BUCKET" --project="$PROJECT_ID" || true

sleep 20
echo "Setup done for project ${PROJECT_ID}, region ${REGION}."
