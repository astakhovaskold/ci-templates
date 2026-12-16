# syntax=docker/dockerfile:1.7
# Strapi CMS (bookworm-slim + SHARP_IGNORE_GLOBAL_LIBVIPS=1 set at install time + pre-warmed Corepack cache)

FROM node:22-bookworm-slim AS build
RUN apt-get update \
 && apt-get install -y --no-install-recommends build-essential python3 libvips-dev \
 && rm -rf /var/lib/apt/lists/*

ENV YARN_HTTP_TIMEOUT=600000 \
    YARN_NODE_LINKER=node-modules \
    SHARP_IGNORE_GLOBAL_LIBVIPS=1 \
    COREPACK_HOME=/opt/corepack

WORKDIR /opt/app
COPY package.json yarn.lock* .yarnrc.yml* tsconfig*.json ./
COPY .yarn* ./.yarn/
RUN corepack enable \
 && yarn --version \
 && npm install -g node-gyp \
 && if [ -f .yarnrc.yml ]; then yarn install --immutable; else yarn install --frozen-lockfile; fi

ENV PATH=/opt/app/node_modules/.bin:$PATH \
    NODE_ENV=production \
    NODE_OPTIONS=--max-old-space-size=4096

COPY . .

ARG PUBLIC_URL=""
ARG APP_KEYS="build-only-1,build-only-2,build-only-3,build-only-4"
ENV PUBLIC_URL=${PUBLIC_URL} APP_KEYS=${APP_KEYS}

RUN yarn build

FROM node:22-bookworm-slim AS runner
RUN corepack enable
ENV NODE_ENV=production \
    STRAPI_TELEMETRY_DISABLED=true \
    STRAPI_DATA_DIR=/opt/app/data \
    COREPACK_HOME=/opt/corepack \
    PATH=/opt/app/node_modules/.bin:$PATH

WORKDIR /opt/app
COPY --from=build --chown=node:node /opt/corepack /opt/corepack
COPY --from=build --chown=node:node /opt/app ./
RUN mkdir -p /opt/app/data && chown -R node:node /opt/app/data

# On Kubernetes set securityContext.fsGroup: 1000 so mounted PVCs are writable by `node`.
USER node
EXPOSE 1337
CMD ["yarn", "start"]
