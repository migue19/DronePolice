#!/bin/sh
# Corre las pruebas contra un PostgreSQL desechable en Docker.
set -e
cd "$(dirname "$0")/.."
docker rm -f dronepolice-test-db >/dev/null 2>&1 || true
docker run -d --name dronepolice-test-db -e POSTGRES_PASSWORD=test -p 127.0.0.1:55432:5432 postgres:17.9-bookworm >/dev/null
trap 'docker rm -f dronepolice-test-db >/dev/null' EXIT
until docker exec dronepolice-test-db pg_isready -U postgres >/dev/null 2>&1; do sleep 1; done
sleep 1
TEST_DATABASE_URL=postgres://postgres:test@127.0.0.1:55432/postgres node --test test/*.test.js
