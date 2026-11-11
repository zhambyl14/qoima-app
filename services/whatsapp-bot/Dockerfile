# QOIMA WhatsApp OTP bot. One container = one WhatsApp session (never run two).
# Railway: Root Directory /services/whatsapp-bot, Volume at /data, ONE replica.
FROM node:22-bookworm-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends chromium fonts-liberation fonts-noto-color-emoji ca-certificates \
 && rm -rf /var/lib/apt/lists/*
ENV PUPPETEER_SKIP_DOWNLOAD=true \
    PUPPETEER_EXECUTABLE_PATH=/usr/bin/chromium \
    SESSION_DIR=/data/.wwebjs_auth \
    HOST=0.0.0.0 \
    PORT=3001 \
    NODE_ENV=production
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force
COPY index.mjs bot.mjs ./
# No VOLUME instruction: Railway rejects it. Railway: attach a Volume at /data; VPS: docker-compose.yml mounts it.
EXPOSE 3001
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s CMD node -e "fetch('http://127.0.0.1:'+(process.env.PORT||3001)+'/health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"
CMD ["node", "index.mjs"]
