# Dockerfiles Reference

All templates in [dockerfiles/](../dockerfiles/) use BuildKit syntax (`# syntax=docker/dockerfile:1.7`) and run containers as **non-root users** for Kubernetes `runAsNonRoot` compatibility.

## Selection Matrix

| Stack / Runtime | Template | Base Image | Port | Non-root User | Notes |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Next.js (`output: 'standalone'`) | [nextjs-standalone.Dockerfile](../dockerfiles/nextjs-standalone.Dockerfile) | `node:22-bookworm-slim` | `3000` | `nextjs` (`1001`) | Smallest Next.js image; includes `libvips42` for `sharp` |
| Next.js (`yarn start`) | [nextjs-standard.Dockerfile](../dockerfiles/nextjs-standard.Dockerfile) | `node:22-bookworm-slim` | `3000` | `nextjs` (`1001`) | Use when `output: 'standalone'` is disabled |
| Strapi CMS | [strapi.Dockerfile](../dockerfiles/strapi.Dockerfile) | `node:22-bookworm-slim` | `1337` | `node` (`1000`) | Pre-warms Corepack & sets `SHARP_IGNORE_GLOBAL_LIBVIPS=1` during install |
| NestJS / Node API (`pnpm`) | [nestjs-api.Dockerfile](../dockerfiles/nestjs-api.Dockerfile) | `node:22-alpine` | `3000` | `node` (`1000`) | Multi-stage `dist/main.js`; switch to `bookworm-slim` if native C++ addons are needed |
| Static SPA / SSG (Vite, Astro, Pug) | [static-nginx.Dockerfile](../dockerfiles/static-nginx.Dockerfile) | `nginxinc/nginx-unprivileged:1.27-alpine` | `8080` | `101` | Pair with [nginx-spa.conf](../dockerfiles/nginx-spa.conf); configurable `BUILD_CMD` & `DIST_DIR` |
| Python Worker / Telegram Bot (`uv`) | [python-uv.Dockerfile](../dockerfiles/python-uv.Dockerfile) | `ghcr.io/astral-sh/uv:python3.12-bookworm-slim` | — | `appuser` (`1001`) | Bytecode-compiled `.venv` on `PATH` |
| Python Worker + Chromium | [python-playwright.Dockerfile](../dockerfiles/python-playwright.Dockerfile) | `python:3.13-slim` | — | `appuser` (`1001`) | Caches deps + Chromium layer before `COPY . .` |

## Practical Notes

- **Next.js Standalone vs Standard:** Prefer `nextjs-standalone.Dockerfile` (`output: 'standalone'` in `next.config.*`). Keep `nextjs-standard.Dockerfile` only when custom Next.js runtime/server resolution requires full `node_modules`.
- **Strapi on Kubernetes PVCs:** Mount uploads volume at `/opt/app/data` (or `/opt/app/public/uploads`) and set `podSecurityContext.fsGroup: 1000` so `USER node` can write files without running as root.
- **Static Nginx:** Copy `nginx-spa.conf` alongside your app's `Dockerfile` in the build context. Exposes `/healthz` returning `200 ok` (`text/plain`).
