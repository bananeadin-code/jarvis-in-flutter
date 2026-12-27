ARG CLAUDE_CODE_VERSION=2.1.358

FROM dart:stable AS build

WORKDIR /app
COPY packages/protocol/pubspec.* packages/protocol/
COPY services/brain/pubspec.* services/brain/
RUN cd services/brain && dart pub get

COPY packages/protocol packages/protocol
COPY services/brain services/brain
RUN cd services/brain && dart build cli --target bin/server.dart -o output

FROM debian:trixie-slim AS claude
ARG CLAUDE_CODE_VERSION
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl \
 && curl -fsSL https://claude.ai/install.sh | bash -s "${CLAUDE_CODE_VERSION}" \
 && cp -L /root/.local/bin/claude /usr/local/bin/claude \
 && /usr/local/bin/claude --version

FROM debian:trixie-slim AS subscription
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --uid 10001 --create-home --home-dir /home/jarvis jarvis \
 && mkdir -p /data \
 && chown jarvis:jarvis /data
COPY --from=claude /usr/local/bin/claude /usr/local/bin/claude
COPY --from=build /app/services/brain/output/bundle/ /app/
ENV JARVIS_HOME=/data \
    HOME=/data/home \
    DISABLE_UPDATES=1
USER jarvis
EXPOSE 8080
CMD ["/app/bin/server"]

FROM scratch AS api
COPY --from=build /runtime/ /
COPY --from=build /app/services/brain/output/bundle/ /app/
EXPOSE 8080
CMD ["/app/bin/server"]