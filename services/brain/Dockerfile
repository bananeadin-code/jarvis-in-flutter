FROM dart:stable AS build

WORKDIR /app
COPY packages/protocol/pubspec.* packages/protocol/
COPY services/brain/pubspec.* services/brain/
RUN cd services/brain && dart pub get

COPY packages/protocol packages/protocol
COPY services/brain services/brain
RUN cd services/brain && dart build cli --target bin/server.dart -o output

FROM scratch
COPY --from=build /runtime/ /
COPY --from=build /app/services/brain/output/bundle/ /app/

EXPOSE 8080
CMD ["/app/bin/server"]