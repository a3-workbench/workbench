# Built locally by scripts/build.sh from the pinned Odin/SDL build image.
FROM localhost/a3wb-build
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    xvfb xauth weston libgl1-mesa-dri libegl1 libxkbcommon0 libwayland-egl1 libdecor-0-0 \
    && rm -rf /var/lib/apt/lists/*
