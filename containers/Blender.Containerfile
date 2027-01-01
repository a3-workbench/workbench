FROM localhost/a3wb-build
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends blender python3 \
    && rm -rf /var/lib/apt/lists/*
