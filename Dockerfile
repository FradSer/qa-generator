# QA Generator Production Dockerfile
# Multi-stage build for optimized production image

# The Next.js server launches the Bun CLI at runtime.
FROM oven/bun:1.3.11-alpine AS bun
FROM node:22-alpine AS base
COPY --from=bun /usr/local/bin/bun /usr/local/bin/bun

# Stage 1: Dependencies and build
FROM base AS builder

# Set working directory
WORKDIR /app

# Install dependencies needed for building
RUN apk add --no-cache libc6-compat

# Copy package files
COPY package.json bun.lock ./

# Install dependencies
RUN bun install --frozen-lockfile --ignore-scripts

# Copy source code
COPY . .

# Build the application
RUN bun run build

# Stage 2: Production runtime
FROM base AS runtime

# Set NODE_ENV
ENV NODE_ENV=production
ENV NEXT_TELEMETRY_DISABLED=1

# Create app user
RUN addgroup --system --gid 1001 nodejs
RUN adduser --system --uid 1001 nextjs

# Set working directory
WORKDIR /app

# Install runtime dependencies
RUN apk add --no-cache \
    dumb-init \
    curl \
    tini

# Copy package files
COPY package.json bun.lock ./

# Keep the CLI and its dependencies alongside Next.js.
RUN bun install --frozen-lockfile --production --ignore-scripts && bun pm cache rm
COPY --from=builder --chown=nextjs:nodejs /app/.next ./.next
COPY --from=builder --chown=nextjs:nodejs /app/app.ts /app/next.config.mjs ./
COPY --from=builder --chown=nextjs:nodejs /app/providers ./providers
COPY --from=builder --chown=nextjs:nodejs /app/generators ./generators
COPY --from=builder --chown=nextjs:nodejs /app/prompts ./prompts

# Copy production scripts and utilities
COPY --from=builder --chown=nextjs:nodejs /app/scripts ./scripts
COPY --from=builder --chown=nextjs:nodejs /app/utils ./utils
COPY --from=builder --chown=nextjs:nodejs /app/services ./services
COPY --from=builder --chown=nextjs:nodejs /app/workers ./workers
COPY --from=builder --chown=nextjs:nodejs /app/types ./types
COPY --from=builder --chown=nextjs:nodejs /app/config ./config

# Create data directory
RUN mkdir -p /app/data /app/logs && \
    chown -R nextjs:nodejs /app/data /app/logs

# Set permissions
RUN chmod +x /app/scripts/*.js /app/scripts/*.sh

# Health check
COPY --from=builder /app/scripts/docker-healthcheck.sh /usr/local/bin/
RUN chmod +x /usr/local/bin/docker-healthcheck.sh
HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
    CMD /usr/local/bin/docker-healthcheck.sh

# Expose port
EXPOSE 3000

# Use tini for proper signal handling
ENTRYPOINT ["/sbin/tini", "--"]

# Switch to non-root user
USER nextjs

# Start the application
CMD ["node", "node_modules/next/dist/bin/next", "start"]
