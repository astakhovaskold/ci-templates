#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

PASS=0
FAIL=0

assert_ok() {
  local desc="$1"
  shift
  if "$@"; then
    echo "PASS: $desc"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $desc" >&2
    FAIL=$((FAIL + 1))
  fi
}

echo "=== Reference Dockerfiles (Task 1.4) ==="

FILES=(
  nextjs-standalone.Dockerfile
  nextjs-standard.Dockerfile
  strapi.Dockerfile
  nestjs-api.Dockerfile
  static-nginx.Dockerfile
  nginx-spa.conf
  python-uv.Dockerfile
  python-playwright.Dockerfile
)

for name in "${FILES[@]}"; do
  assert_ok "dockerfiles/$name exists" test -f "dockerfiles/$name"
  if [[ -f "dockerfiles/$name" ]]; then
    assert_ok "dockerfiles/$name contains no hardcoded credentials or private keys" \
      bash -c "! grep -Eiq '(BEGIN .* PRIVATE KEY|ghp_[A-Za-z0-9]+|github_pat_|API_KEY=[a-z0-9]{16,})' 'dockerfiles/$name'"
  fi
done

for df in nextjs-standalone.Dockerfile nextjs-standard.Dockerfile strapi.Dockerfile nestjs-api.Dockerfile static-nginx.Dockerfile python-uv.Dockerfile python-playwright.Dockerfile; do
  path="dockerfiles/$df"
  if [[ -f "$path" ]]; then
    assert_ok "$df defines non-root USER" bash -c "grep -Eq '^USER [a-z0-9_-]+' '$path' && ! grep -Eq '^USER root$' <(tail -n 5 '$path')"
    assert_ok "$df starts with BuildKit syntax directive" bash -c "head -n1 '$path' | grep -Fq '# syntax=docker/dockerfile:1.7'"
  fi
done

if [[ -f dockerfiles/nextjs-standalone.Dockerfile ]]; then
  assert_ok "nextjs-standalone uses real libvips42 package, ensures /app/public, and serves server.js on 3000" \
    bash -c "! grep -Eq '\blibvips\b' dockerfiles/nextjs-standalone.Dockerfile && grep -Fq 'libvips42' dockerfiles/nextjs-standalone.Dockerfile && grep -Fq 'mkdir -p /app/public' dockerfiles/nextjs-standalone.Dockerfile && grep -Fq '.next/standalone' dockerfiles/nextjs-standalone.Dockerfile && grep -Fq 'EXPOSE 3000' dockerfiles/nextjs-standalone.Dockerfile"
fi

if [[ -f dockerfiles/nextjs-standard.Dockerfile ]]; then
  assert_ok "nextjs-standard uses libvips42, ensures /app/public, and exposes 3000" \
    bash -c "! grep -Eq '\blibvips\b' dockerfiles/nextjs-standard.Dockerfile && grep -Fq 'libvips42' dockerfiles/nextjs-standard.Dockerfile && grep -Fq 'mkdir -p /app/public' dockerfiles/nextjs-standard.Dockerfile && grep -Fq 'EXPOSE 3000' dockerfiles/nextjs-standard.Dockerfile && ! grep -Fq '.next/standalone' dockerfiles/nextjs-standard.Dockerfile"
fi

if [[ -f dockerfiles/strapi.Dockerfile ]]; then
  assert_ok "strapi sets SHARP_IGNORE_GLOBAL_LIBVIPS=1 in build, keeps NODE_ENV out of install, caches COREPACK_HOME, and exposes 1337" \
    bash -c "
      grep -Fq 'node:22-bookworm-slim' dockerfiles/strapi.Dockerfile &&
      ! grep -Fq 'alpine' dockerfiles/strapi.Dockerfile &&
      grep -Fq 'libvips-dev' dockerfiles/strapi.Dockerfile &&
      grep -Fq 'COREPACK_HOME=/opt/corepack' dockerfiles/strapi.Dockerfile &&
      grep -Fq 'EXPOSE 1337' dockerfiles/strapi.Dockerfile &&
      awk '/FROM .* AS build/,/yarn install/' dockerfiles/strapi.Dockerfile | grep -Fq 'SHARP_IGNORE_GLOBAL_LIBVIPS=1' &&
      ! awk '/FROM .* AS build/,/yarn install/' dockerfiles/strapi.Dockerfile | grep -Fq 'NODE_ENV=production'
    "
fi

if [[ -f dockerfiles/nestjs-api.Dockerfile ]]; then
  assert_ok "nestjs-api runs dist/main.js on port 3000" \
    bash -c "grep -Fq 'dist/main.js' dockerfiles/nestjs-api.Dockerfile && grep -Fq 'EXPOSE 3000' dockerfiles/nestjs-api.Dockerfile"
fi

if [[ -f dockerfiles/static-nginx.Dockerfile && -f dockerfiles/nginx-spa.conf ]]; then
  assert_ok "static-nginx exposes unprivileged 8080, supports DIST_DIR, and nginx-spa sets text/plain healthz" \
    bash -c "grep -Fq 'EXPOSE 8080' dockerfiles/static-nginx.Dockerfile && grep -Fq 'DIST_DIR' dockerfiles/static-nginx.Dockerfile && grep -Fq 'nginx-spa.conf' dockerfiles/static-nginx.Dockerfile && grep -Fq 'listen 8080;' dockerfiles/nginx-spa.conf && grep -Fq 'default_type text/plain;' dockerfiles/nginx-spa.conf"
fi

if [[ -f dockerfiles/python-uv.Dockerfile ]]; then
  assert_ok "python-uv disables uv cache, activates .venv PATH, and uses frozen no-dev sync" \
    bash -c "grep -Fq 'UV_NO_CACHE=1' dockerfiles/python-uv.Dockerfile && grep -Fq '/app/.venv/bin' dockerfiles/python-uv.Dockerfile && grep -Fq 'uv sync --frozen --no-dev' dockerfiles/python-uv.Dockerfile"
fi

if [[ -f dockerfiles/python-playwright.Dockerfile ]]; then
  assert_ok "python-playwright installs chromium deps before COPY . . and cleans apt lists" \
    bash -c "
      grep -Fq 'playwright install --with-deps chromium' dockerfiles/python-playwright.Dockerfile &&
      grep -Fq 'PLAYWRIGHT_BROWSERS_PATH=' dockerfiles/python-playwright.Dockerfile &&
      awk '/playwright install/,/COPY \. \./' dockerfiles/python-playwright.Dockerfile | grep -Fq 'rm -rf /var/lib/apt/lists/*' &&
      ! awk '/COPY pyproject.toml/,/playwright install/' dockerfiles/python-playwright.Dockerfile | grep -Fq 'COPY . .'
    "
fi

echo "=== Summary: $PASS passed, $FAIL failed ==="
[[ "$FAIL" -eq 0 ]]
