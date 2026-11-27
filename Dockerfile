FROM ubuntu:24.04

# Official Ollama version to install. The main linux-amd64 asset bundles the
# Vulkan backend, which is how Ollama accelerates on Intel Arc GPUs. Bump this to
# pull a newer release (see https://github.com/ollama/ollama/releases).
ARG OLLAMA_VERSION=0.33.2

# Runtime deps:
#   mesa-vulkan-drivers + libvulkan1 -> Intel Arc (ANV) Vulkan driver used by Ollama
#   vulkan-tools                     -> vulkaninfo, for diagnosing GPU detection
#   zstd                             -> extract the .tar.zst release asset
#   ca-certificates/curl             -> fetch + verify the release
RUN apt-get update && apt-get -y upgrade && \
    apt-get install -y --no-install-recommends \
    ca-certificates curl zstd \
    libvulkan1 mesa-vulkan-drivers vulkan-tools \
    && rm -rf /var/lib/apt/lists/*

# Install official Ollama, verifying the download against the release checksum
# before extracting so a tampered/corrupt artifact is rejected rather than run.
WORKDIR /tmp
RUN base="https://github.com/ollama/ollama/releases/download/v${OLLAMA_VERSION}" \
    && curl -fsSL -O "${base}/ollama-linux-amd64.tar.zst" \
    && curl -fsSL -O "${base}/sha256sum.txt" \
    && grep 'ollama-linux-amd64.tar.zst' sha256sum.txt | sha256sum -c - \
    && tar --zstd -xf ollama-linux-amd64.tar.zst -C /usr \
    && rm -f ollama-linux-amd64.tar.zst sha256sum.txt

ENV OLLAMA_HOST="0.0.0.0:11434"
# Force-enable the Vulkan backend (Intel Arc GPU acceleration).
ENV OLLAMA_VULKAN=1
# If multiple Vulkan GPUs are present, pin one by numeric id, e.g. "0".
# ENV GGML_VK_VISIBLE_DEVICES=0

EXPOSE 11434
ENTRYPOINT ["ollama"]
CMD ["serve"]
