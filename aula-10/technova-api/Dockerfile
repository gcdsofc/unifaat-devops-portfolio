# ============================================
# Estágio 1: Dependências (builder)
# ============================================
FROM node:20-alpine AS builder

WORKDIR /app

# Copiar apenas package files primeiro (aproveita cache de layers)
COPY package*.json ./

# Instalar apenas dependências de produção
RUN npm ci --omit=dev && npm cache clean --force

# ============================================
# Estágio 2: Runtime (imagem final)
# ============================================
FROM node:20-alpine AS runtime

LABEL org.opencontainers.image.source="https://github.com/gcdsofc/unifaat-devops-portfolio"
LABEL org.opencontainers.image.description="TechNova API - Sistema de gestão de pedidos"

ENV NODE_ENV=production

WORKDIR /app

# Atualiza pacotes do Alpine (corrige CVEs de openssl/zlib/musl/busybox
# apontadas pelo scan on push do ECR na v1.0.0)
RUN apk upgrade --no-cache

# Usuário não-root
RUN addgroup -g 1001 -S nodejs && \
    adduser -S technova -u 1001 -G nodejs

# Dependências do builder + código da aplicação
COPY --from=builder /app/node_modules ./node_modules
COPY --chown=technova:nodejs package*.json server.js ./

USER technova

EXPOSE 3000

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD wget --no-verbose --tries=1 --spider http://localhost:3000/health || exit 1

CMD ["node", "server.js"]
