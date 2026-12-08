#!/usr/bin/env bash
# One-shot: create the QLever Olympics test environment on Cloud Run.
#
#   export PROJECT_ID=my-gcp-project
#   ./scripts/run-all.sh
#
# Runs: setup (APIs + Artifact Registry) -> build (index + image) -> deploy -> test query.
set -euo pipefail

cd "$(dirname "$0")/.."
: "${PROJECT_ID:?Set PROJECT_ID first, e.g. export PROJECT_ID=my-gcp-project}"

# Invoke via `bash` so the scripts also work when the upload lost the +x bit.
bash scripts/setup.sh
bash scripts/build.sh
bash scripts/deploy.sh
bash scripts/query.sh 'SELECT (COUNT(*) AS ?triples) WHERE { ?s ?p ?o }'
