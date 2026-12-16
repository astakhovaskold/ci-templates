# syntax=docker/dockerfile:1.7
# NestJS / Node.js API (multi-stage pnpm)
# If prod dependencies include Prisma or native addons, either copy node_modules from builder
# or install build tools (python3 make g++) in runner before pnpm install --prod.

FROM node:22-alpine AS builder
WORKDIR /app
RUN corepack enable
COPY package.json pnpm-lock.yaml ./
RUN pnpm install --frozen-lockfile
COPY . .
RUN pnpm run build

FROM node:22-alpine AS runner
WORKDIR /app
ENV NODE_ENV=production \
    PORT=3000

RUN corepack enable
COPY package.json pnpm-lock.yaml ./
RUN pnpm install --prod --frozen-lockfile
COPY --from=builder --chown=node:node /app/dist ./dist

# Uncomment if migrations or runtime scripts live outside dist/:
# COPY --from=builder --chown=node:node /app/drizzle ./drizzle

USER node
EXPOSE 3000
CMD ["node", "dist/main.js"]
