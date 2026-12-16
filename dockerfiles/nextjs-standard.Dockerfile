# syntax=docker/dockerfile:1.7
# Next.js Standard runtime (for apps WITHOUT `output: 'standalone'`, running `yarn start`)
# Note: if your project uses next.config.ts, keep typescript installed in runtime or compile next.config.ts -> .mjs.

FROM node:22-bookworm-slim AS deps
WORKDIR /app
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates libvips42 python3 make g++ \
 && rm -rf /var/lib/apt/lists/*
RUN corepack enable
COPY package.json yarn.lock* .yarnrc.yml* ./
COPY .yarn* ./.yarn/
RUN if [ -f .yarnrc.yml ]; then yarn install --immutable; else yarn install --frozen-lockfile; fi

FROM node:22-bookworm-slim AS builder
WORKDIR /app
RUN corepack enable
COPY --from=deps /app ./
COPY . .
RUN mkdir -p /app/public

ARG NEXT_PUBLIC_API_URL
ENV NEXT_PUBLIC_API_URL=${NEXT_PUBLIC_API_URL} \
    NODE_ENV=production \
    NEXT_TELEMETRY_DISABLED=1

RUN yarn build

FROM node:22-bookworm-slim AS runner
WORKDIR /app
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates libvips42 \
 && rm -rf /var/lib/apt/lists/*
RUN groupadd --system --gid 1001 nodejs \
 && useradd --system --uid 1001 --gid 1001 nextjs

ENV NODE_ENV=production \
    NEXT_TELEMETRY_DISABLED=1 \
    HOSTNAME=0.0.0.0 \
    PORT=3000

COPY package.json yarn.lock* .yarnrc.yml* ./
COPY .yarn* ./.yarn/
RUN corepack enable \
 && if [ -f .yarnrc.yml ]; then yarn workspaces focus --production; else yarn install --frozen-lockfile --production=true; fi

COPY --from=builder --chown=nextjs:nodejs /app/public ./public
COPY --from=builder --chown=nextjs:nodejs /app/.next ./.next
COPY --from=builder --chown=nextjs:nodejs /app/next.config.* ./

USER nextjs
EXPOSE 3000
CMD ["yarn", "start"]
