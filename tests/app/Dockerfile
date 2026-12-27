# Has what CI expects of an app: stage build-cache, three build arguments, compiled files in /app/target.
FROM scratch AS build-cache

FROM busybox AS build
WORKDIR /app
ARG BUILD_VERSION CARGO_PROFILE_RELEASE_LTO CARGO_PROFILE_RELEASE_CODEGEN_UNITS
RUN --mount=type=cache,target=/app/target,from=build-cache \
    printf '#!/bin/sh\necho "app %s, lto %s, started from %s"\n' \
        "$BUILD_VERSION" "${CARGO_PROFILE_RELEASE_LTO:-on}" "$(cat target/compiled)" >/program \
    && chmod +x /program && echo "$BUILD_VERSION" >target/compiled

FROM busybox
COPY --from=build /program /app
ENTRYPOINT ["/app"]
