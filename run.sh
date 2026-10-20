#!/bin/bash
set -e

if [ "${1:-}" = "tunnel" ]; then
  exec tini -- obot "$@"
fi

# Wait for PostgreSQL to accept TCP connections on the port Obot connects to.
# A Unix-socket check is not enough: on a fresh volume the PostgreSQL entrypoint
# initializes the database with a temporary server bound to the socket only,
# stops it, and then starts the real server on 5432. A socket check passes
# against that temporary server, so Obot can start, be refused over TCP, and
# exit before PostgreSQL is actually listening.
check_postgres_active() {
  for i in {1..30}; do
    if pg_isready -q -h 127.0.0.1 -p 5432; then
      echo "PostgreSQL is active and ready!"
      return 0
    fi
    echo "Waiting for PostgreSQL to become active... ($i/30)"
    sleep 2
  done
  echo "PostgreSQL did not become active in time."
  exit 1
}

source /obot-providers/.envrc.providers

mkdir -p /data/cache

if [ -z "$OBOT_SERVER_DSN" ]; then
  echo "OBOT_SERVER_DSN is not set. Starting PostgreSQL process..."

  # Start PostgreSQL in the background
  echo "Starting PostgreSQL server..."

  /usr/bin/docker-entrypoint.sh postgres &

  check_postgres_active
  export OBOT_SERVER_DSN="postgresql://${POSTGRES_USER}:${POSTGRES_PASSWORD}@localhost:5432/${POSTGRES_DB}"
fi

exec tini -- obot server
