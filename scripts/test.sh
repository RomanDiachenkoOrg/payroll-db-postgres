#!/usr/bin/env sh
# Run the pgTAP suite against a running stack (docker compose up -d first).
set -e
docker compose --profile test run --rm tests
