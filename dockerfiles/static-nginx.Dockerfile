# syntax=docker/dockerfile:1.7
# Static frontend (Vite/React, Astro, Pug+Tailwind) built in Node and served unprivileged on port 8080

FROM node:22-alpine AS builder
WORKDIR /app
RUN corepack enable
COPY package.json yarn.lock* pnpm-lock.yaml* package-lock.json* ./
RUN if [ -f pnpm-lock.yaml ]; then pnpm install --frozen-lockfile; \
    elif [ -f yarn.lock ]; then yarn install --frozen-lockfile || yarn install --immutable; \
    elif [ -f package-lock.json ]; then npm ci; \
    else npm install; fi

COPY . .
ARG BUILD_CMD="npm run build"
ARG DIST_DIR="dist"
RUN sh -c "$BUILD_CMD" && mv "/app/${DIST_DIR}" /app/_out

FROM nginxinc/nginx-unprivileged:1.27-alpine AS runner
COPY --from=builder /app/_out /usr/share/nginx/html
# Keep nginx-spa.conf in your Docker build context (default `.`).
COPY nginx-spa.conf /etc/nginx/conf.d/default.conf

USER 101
EXPOSE 8080
CMD ["nginx", "-g", "daemon off;"]
