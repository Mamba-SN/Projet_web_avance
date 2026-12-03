FROM node:20-alpine

WORKDIR /app

# Installation des dépendances de production uniquement
COPY package.json ./
RUN npm install --omit=dev && npm cache clean --force

# Copie du code applicatif et du contrat OpenAPI
COPY src/ ./src/
COPY openapi.yaml ./openapi.yaml

# Utilisateur non-root pour la sécurité
RUN addgroup -S appgroup && adduser -S appuser -G appgroup
USER appuser

ENV NODE_ENV=production
ENV PORT=3000

EXPOSE 3000

HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -qO- http://127.0.0.1:3000/health || exit 1

CMD ["node", "src/server.js"]
