# QOIMA kaspi-bridge (multi-merchant). ONE instance only: Kaspi cashier sessions cannot be shared between replicas.
FROM node:22-alpine
ENV NODE_ENV=production \
    DATA_DIR=/data
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force
COPY server.js qoima.mjs ./
COPY src ./src
# Railway sets PORT; /data must be a Railway Volume (per-merchant device identity and encrypted sessions live there).
CMD ["node", "--max-old-space-size=160", "server.js"]
