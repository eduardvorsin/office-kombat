# Relay-only standalone container (without build/web).
# For all-in-one Render.com deployment (build/web + /ws), use Runtime: Node
# from the repository root with Start Command: node relay_server/node/server.mjs (or render.yaml).
FROM node:22-alpine
WORKDIR /app
COPY package.json server.mjs ./
ENV PORT=8787
EXPOSE 8787
CMD ["node", "server.mjs"]
