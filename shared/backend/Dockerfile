FROM node:20-alpine

WORKDIR /app

# Copie du manifeste et des dépendances (réutilise node_modules si déjà présent localement)
COPY package.json ./
COPY . ./
RUN if [ ! -d node_modules ]; then npm install --omit=dev && npm cache clean --force; fi

# Utilisateur non-root pour la sécurité
RUN addgroup -S appgroup && adduser -S appuser -G appgroup
USER appuser

ENV NODE_ENV=production
ENV PORT=3000

EXPOSE 3000

HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -qO- http://127.0.0.1:3000/health || exit 1

CMD ["node", "src/server.js"]
