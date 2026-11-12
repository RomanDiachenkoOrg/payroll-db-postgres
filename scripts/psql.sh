#!/usr/bin/env sh
# Open a psql session in the running database container.
exec docker compose exec db psql -U postgres -d payroll "$@"
