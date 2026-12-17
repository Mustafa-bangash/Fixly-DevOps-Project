# syntax=docker/dockerfile:1
# Rebuild every stage on musl; do not copy glibc native modules from Debian.
FROM node:24-alpine3.23@sha256:5628fc5dfc8988bba1d56977ef27a39c4d42e3f33f6cf59c207e19e1379c8b35 AS base
RUN apk upgrade --no-cache && apk add --no-cache openssl ca-certificates
WORKDIR /app

FROM base AS dependencies
COPY src/Backend/package*.json ./
RUN npm ci && npm cache clean --force

FROM dependencies AS generated
COPY src/Backend/prisma ./prisma
COPY src/Backend/prisma7.config.ts ./
COPY src/Backend/src ./src
# Preserve the generated client (the source context excludes generated files).
RUN ./node_modules/.bin/prisma generate --config prisma7.config.ts

FROM generated AS migration
# CLI runs directly with Node; do not ship npm and its unused dependency tree.
RUN rm -rf /usr/local/lib/node_modules/npm /usr/local/bin/npm /usr/local/bin/npx
COPY docker/migrate.mjs ./docker/migrate.mjs
USER node
CMD ["node", "docker/migrate.mjs"]

FROM generated AS production-dependencies
RUN npm prune --omit=dev && npm cache clean --force

FROM base AS runtime
ENV NODE_ENV=production PORT=5000 FIXLY_BIND_HOST=0.0.0.0
RUN rm -rf /usr/local/lib/node_modules/npm /usr/local/bin/npm /usr/local/bin/npx
COPY --from=production-dependencies --chown=node:node /app/node_modules ./node_modules
COPY --from=generated --chown=node:node /app/src ./src
COPY --from=generated --chown=node:node /app/package*.json ./
USER node
EXPOSE 5000
HEALTHCHECK --interval=15s --timeout=5s --start-period=30s --retries=5 CMD node -e "fetch('http://127.0.0.1:5000/health').then(r=>{if(!r.ok)process.exit(1)}).catch(()=>process.exit(1))"
CMD ["node", "src/app.js"]
