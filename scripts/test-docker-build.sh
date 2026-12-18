#!/usr/bin/env sh
# Regression test for the Docker image (issue #1).
#
# Builds the image for every platform the release workflow publishes and
# checks that each one starts and answers on /api/health.
#
# Usage: scripts/test-docker-build.sh [platform ...]
#   default platforms: linux/amd64 linux/arm64 linux/arm/v7
# Requires Docker with buildx (and QEMU/binfmt for foreign platforms).
set -eu

cd "$(dirname "$0")/.."

PLATFORMS=${*:-"linux/amd64 linux/arm64 linux/arm/v7"}
PORT=${PORT:-3999}
failed=""

for platform in $PLATFORMS; do
  tag="traefik-manager-test:$(echo "$platform" | tr '/' '-')"
  name="traefik-manager-test-$(echo "$platform" | tr '/' '-')"
  echo "==> $platform: building"
  if ! docker buildx build --platform "$platform" --load -t "$tag" .; then
    echo "FAIL $platform: build failed"
    failed="$failed $platform"
    continue
  fi

  echo "==> $platform: starting container"
  docker rm -f "$name" >/dev/null 2>&1 || true
  docker run -d --platform "$platform" --name "$name" -p "$PORT:3000" "$tag" >/dev/null

  ok=""
  i=0
  while [ $i -lt 30 ]; do
    if curl -fsS "http://localhost:$PORT/api/health" >/dev/null 2>&1; then
      ok=1
      break
    fi
    i=$((i + 1))
    sleep 2
  done

  if [ -n "$ok" ]; then
    echo "PASS $platform: /api/health returned 200"
  else
    echo "FAIL $platform: /api/health did not return 200"
    docker logs "$name" 2>&1 | tail -20
    failed="$failed $platform"
  fi
  docker rm -f "$name" >/dev/null 2>&1 || true
done

if [ -n "$failed" ]; then
  echo "Docker image test failed for:$failed"
  exit 1
fi
echo "Docker image test passed for: $PLATFORMS"
