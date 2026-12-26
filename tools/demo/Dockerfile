# The sample service in a container, on Linux, macOS and Windows. Nothing is installed or written outside Docker:
#   docker compose -f tools/demo/compose.yaml up --build
# The first stage has every tool for the engine and the operator app.
FROM ubuntu:26.04 AS tools
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    build-essential ca-certificates clang cmake curl git iproute2 libclang-dev pkg-config python3 python3-venv rustup unzip xz-utils \
    libasound2-dev libavcodec-dev libavdevice-dev libavfilter-dev libavformat-dev libavutil-dev libfontconfig-dev \
    libswresample-dev libswscale-dev libvulkan1 mesa-vulkan-drivers \
  && rm -rf /var/lib/apt/lists/*
COPY tools/package/flutter-sdk.json /opt/flutter-sdk.json
RUN mkdir /opt/flutter /src && chown ubuntu:ubuntu /opt/flutter /src
USER ubuntu
ENV PATH=/opt/flutter/bin:/home/ubuntu/.cargo/bin:$PATH
RUN pin() { python3 -c "import json; print(json.load(open('/opt/flutter-sdk.json'))['$1'])"; } \
  && git clone -q --depth 1 --branch "$(pin version)" https://github.com/flutter/flutter.git /opt/flutter \
  && test "$(git -C /opt/flutter rev-parse HEAD)" = "$(pin revision)" \
  && flutter --disable-analytics && flutter precache --web
WORKDIR /src
COPY --chown=ubuntu rust-toolchain.toml ./
# The first call of cargo installs the version in rust-toolchain.toml.
RUN cargo --version

FROM tools AS engine
COPY --chown=ubuntu . .
RUN --mount=type=cache,target=/home/ubuntu/.cargo/registry,uid=1000,gid=1000 \
    --mount=type=cache,target=/home/ubuntu/.cargo/git,uid=1000,gid=1000 \
    --mount=type=cache,target=/src/target,uid=1000,gid=1000 \
    cargo build --locked --release --manifest-path core/Cargo.toml --target-dir target --bin mypresenter \
    && cp target/release/mypresenter /home/ubuntu/mypresenter

FROM tools AS app
COPY --chown=ubuntu ui ui
RUN --mount=type=cache,target=/home/ubuntu/.pub-cache,uid=1000,gid=1000 \
    cd ui && flutter pub get --enforce-lockfile \
    && flutter build web --release --no-pub --wasm --no-web-resources-cdn --base-href /

FROM tools AS demo
# Fonts for songs in Chinese, Japanese, Korean, Thai, Hindi and Tamil. Windows and macOS have their own.
USER root
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends fonts-noto-cjk fonts-noto-core \
  && rm -rf /var/lib/apt/lists/*
USER ubuntu
COPY --chown=ubuntu . .
COPY --chown=ubuntu --from=engine /home/ubuntu/mypresenter target/release/mypresenter
COPY --chown=ubuntu --from=app /src/ui/build/web ui/build/web
RUN python3 -m venv target/demo/venv && target/demo/venv/bin/pip install -q "$(grep '^aiohttp==' gateway/requirements.txt)"
# The port of a container is reachable only through the address that compose.yaml opens: this computer.
ENV HOST=0.0.0.0
ENTRYPOINT ["tools/demo/run"]
