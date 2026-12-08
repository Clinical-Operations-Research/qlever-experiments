#!/usr/bin/env bash
# Enable direct IAP (Identity-Aware Proxy) on the QLever UI Cloud Run service.
# No load balancer, no custom domain, no extra cost (GA since March 2026).
# Works on the default *.run.app URL: browser -> Google login -> IAP -> Cloud Run.
#
#   export PROJECT_ID=cos-discovery
#   export IAP_USERS="user:chak@applicative.co,user:m.martorana@umcutrecht.nl"
#   ./scripts/enable-iap.sh
#
# Requirements:
#  - roles/run.admin on the project to run `--iap` (ask an admin once, or enable
#    IAP once via the Console: Cloud Run -> service -> Security -> IAP)
#  - project-level IAM rights to grant the roles below
# Note: org policy constraints/iam.allowedPolicyMemberDomains may restrict which
# members can be granted (e.g. only your own domain).
set -euo pipefail

: "${PROJECT_ID:?Set PROJECT_ID first, e.g. export PROJECT_ID=cos-discovery}"
REGION="${REGION:-europe-west4}"
SERVICE="${SERVICE:-qlever-olympics-ui}"
IAP_USERS="${IAP_USERS:-user:$(gcloud config get-value account)}"
PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"
IAP_SA="service-${PROJECT_NUMBER}@gcp-sa-iap.iam.gserviceaccount.com"

gcloud services enable iap.googleapis.com

# Modifying IAP access policies needs roles/iap.admin on the project.
# Grant it to the active account if possible (needs project IAM admin rights).
ACCOUNT="$(gcloud config get-value account)"
if ! gcloud projects add-iam-policy-binding "$PROJECT_ID" \
      --member="user:${ACCOUNT}" --role="roles/iap.admin" >/dev/null 2>&1; then
  echo "WARNING: could not grant roles/iap.admin to ${ACCOUNT}; ask an admin to run:"
  echo "  gcloud projects add-iam-policy-binding ${PROJECT_ID} --member=user:${ACCOUNT} --role=roles/iap.admin"
fi

# 1. Enable IAP on the service (needs roles/run.admin on the project).
gcloud run services update "$SERVICE" --region "$REGION" --iap

# 2. Let the IAP service agent invoke the service (project-level covers all services).
gcloud projects add-iam-policy-binding "$PROJECT_ID" \
  --member="serviceAccount:${IAP_SA}" \
  --role="roles/run.invoker"

# 3. Grant the users access. For direct IAP on Cloud Run the role is
#    roles/iap.httpsResourceAccessor, granted via the IAP-specific command
#    (roles/iap.allowedWebServiceUser is NOT supported at project level here).
#    Modifying IAP policies needs roles/iap.admin on the project.
IFS=',' read -ra USERS <<< "$IAP_USERS"
for U in "${USERS[@]}"; do
  gcloud iap web add-iam-policy-binding \
    --member="${U}" \
    --role="roles/iap.httpsResourceAccessor" \
    --region="${REGION}" \
    --resource-type=cloud-run \
    --service="${SERVICE}"
done

URL="$(gcloud run services describe "$SERVICE" --region "$REGION" --format='value(status.url)')"
echo "IAP enabled on ${SERVICE}."
echo "Open in a browser (Google login): ${URL}"
echo "Verify: gcloud run services describe ${SERVICE} --region ${REGION} | grep -i iap"
