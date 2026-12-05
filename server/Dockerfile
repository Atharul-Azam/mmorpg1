# Compile the TypeScript, then add it to the matching Nakama image.
FROM node:22-bookworm AS build
WORKDIR /app
COPY package.json ./
RUN npm install --no-audit --no-fund
COPY tsconfig.json ./
COPY src ./src
RUN npm run build

FROM registry.heroiclabs.com/heroiclabs/nakama:3.30.0
COPY --from=build /app/build/index.js /nakama/data/modules/build/index.js
