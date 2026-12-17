# syntax=docker/dockerfile:1
FROM node:24-bookworm-slim AS build
WORKDIR /app
COPY src/Frontend/Fixly-Client/package*.json ./
RUN npm ci && npm cache clean --force
COPY src/Frontend/Fixly-Client/ ./
# Public same-origin path only; no credentials or runtime secrets enter this build.
ENV VITE_API_URL=/api
RUN npm run build

FROM nginxinc/nginx-unprivileged:1.28-alpine AS runtime
USER root
# Optional upstream modules pin the old server ABI; this proxy uses none of them.
RUN apk del nginx-module-geoip nginx-module-image-filter nginx-module-njs nginx-module-xslt \
    && apk add --upgrade --no-cache nginx \
    && apk upgrade --no-cache
COPY docker/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/dist /usr/share/nginx/html
USER 101
EXPOSE 8080
HEALTHCHECK --interval=15s --timeout=5s --start-period=10s --retries=5 CMD wget -q -O /dev/null http://127.0.0.1:8080/nginx-health || exit 1
