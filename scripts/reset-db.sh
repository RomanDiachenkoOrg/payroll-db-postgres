#!/usr/bin/env sh
# Drop the database volume and rebuild everything from the migrations.
set -e
docker compose down -v
docker compose up -d
