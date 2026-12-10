#!/usr/bin/env bash
# Send a SPARQL query to the deployed QLever endpoint and print the JSON result.
#
#   export PROJECT_ID=my-gcp-project
#   ./scripts/query.sh                                  # default: count all triples
#   ./scripts/query.sh 'SELECT ?s ?p ?o WHERE { ?s ?p ?o } LIMIT 10'
set -euo pipefail

REGION="${REGION:-europe-west4}"
SERVICE="${SERVICE:-qlever-olympics-test}"
# Default query in single quotes: the braces in SPARQL conflict with the
# ${1:-...} expansion syntax, so avoid that form here.
if [ $# -gt 0 ]; then
  QUERY="$1"
else
  QUERY='SELECT (COUNT(*) AS ?triples) WHERE { ?s ?p ?o }'
fi

# Resolve the service URL. `gcloud run services describe` needs run.services.get
# (roles/run.viewer); users with only roles/run.invoker can set SERVICE_URL
# directly instead.
if [ -n "${SERVICE_URL:-}" ]; then
  URL="$SERVICE_URL"
elif URL="$(gcloud run services describe "$SERVICE" --region "$REGION" --format='value(status.url)' 2>/dev/null)"; then
  :
else
  echo "ERROR: cannot describe service '${SERVICE}' (needs roles/run.viewer)." >&2
  echo "Set SERVICE_URL to the service URL instead, e.g.:" >&2
  echo "  SERVICE_URL=https://${SERVICE}-<hash>.${REGION}.run.app bash scripts/query.sh" >&2
  exit 1
fi
echo "Endpoint: ${URL}"
echo "Query:    ${QUERY}"
echo

# The service is IAM-protected (no allUsers). Send the identity token via
# X-Serverless-Authorization: Cloud Run consumes this header for the IAM check
# and does NOT forward a mangled Authorization header to the container (QLever
# rejects an Authorization header that doesn't start with "Bearer ").
TOKEN="$(gcloud auth print-identity-token)"
if [ -z "$TOKEN" ]; then
  echo "WARNING: empty identity token, the request will likely get a 401/403." >&2
fi
curl -sG "$URL" \
  -H "X-Serverless-Authorization: Bearer ${TOKEN}" \
  -H 'Accept: application/sparql-results+json' \
  --data-urlencode "query=${QUERY}"
echo
