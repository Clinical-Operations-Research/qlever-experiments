#!/bin/bash
# Entrypoint for the QLever container on Cloud Run.
# Cloud Run injects $PORT and expects the ingress container to listen on 0.0.0.0:$PORT.
# All settings can be overridden via environment variables on the service.
set -euo pipefail

# QLEVER_PORT wins over PORT: in the UI service the QLever engine runs as a
# sidecar on a fixed localhost port, while Cloud Run injects PORT for the ingress.
PORT="${QLEVER_PORT:-${PORT:-8080}}"
INDEX_PREFIX="${INDEX_PREFIX:-/data/olympics}"
NUM_THREADS="${NUM_THREADS:-4}"
MEMORY_FOR_QUERIES="${MEMORY_FOR_QUERIES:-2G}"
CACHE_MAX_SIZE="${CACHE_MAX_SIZE:-1G}"
CACHE_MAX_SIZE_SINGLE_ENTRY="${CACHE_MAX_SIZE_SINGLE_ENTRY:-512M}"
CACHE_MAX_NUM_ENTRIES="${CACHE_MAX_NUM_ENTRIES:-200}"
QUERY_TIMEOUT="${QUERY_TIMEOUT:-300s}"

echo "Starting qlever-server: index=${INDEX_PREFIX} port=${PORT} threads=${NUM_THREADS}"

# Flags as used by the `qlever` CLI (qlever-control start.py):
#   -i index prefix, -p port, -j threads, -m memory for queries,
#   -c cache max size, -e cache max single entry, -k cache max num entries,
#   -s query timeout. `exec` so qlever-server receives SIGTERM directly.
exec qlever-server \
  -i "$INDEX_PREFIX" \
  -p "$PORT" \
  -j "$NUM_THREADS" \
  -m "$MEMORY_FOR_QUERIES" \
  -c "$CACHE_MAX_SIZE" \
  -e "$CACHE_MAX_SIZE_SINGLE_ENTRY" \
  -k "$CACHE_MAX_NUM_ENTRIES" \
  -s "$QUERY_TIMEOUT" \
  --no-metrics-log \
  --no-resource-usage-log
