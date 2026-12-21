FROM node:22-alpine

WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

COPY index.js ./
COPY lib/ ./lib/

# Run as the unprivileged user that ships with the node image
USER node

# The server speaks MCP over stdio
ENTRYPOINT ["node", "index.js"]
