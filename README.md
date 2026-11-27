# Ollama for Intel Arc GPUs (Vulkan)

Docker image that runs the **official** [Ollama](https://ollama.com) build on Intel Arc GPUs using Ollama's built-in **Vulkan** backend. Drop-in replacement for the standard Ollama container — same API on port 11434 — able to run current models (e.g. `qwen3-vl`) on Intel Arc hardware.

**Why Vulkan (not IPEX-LLM):** Intel's IPEX-LLM Ollama portable build is archived and frozen at an old Ollama version, so it cannot load recent models like `qwen3-vl`. Official Ollama now accelerates Intel Arc GPUs through Vulkan, which tracks the latest Ollama releases and model support.

**Supported GPUs:** Intel Arc A-series (A380, A750, A770) and B-series (B580 and newer) with a working kernel driver (`i915` or `xe`) on the host and `/dev/dri` passed into the container.

## How GPU access works

- The **host** provides the GPU via its kernel driver and the `/dev/dri` device nodes.
- The **container** provides the Intel Vulkan user-space driver (Mesa ANV) plus the official Ollama binary with its bundled Vulkan backend.
- Passing `--device=/dev/dri` connects the two. No `--privileged` required.

## Install on Unraid

### Via Community Applications

1. Open the **Apps** tab in Unraid.
2. Search for **ollama-intel-gpu** and click **Install**.
3. Configure:
   - **Model Storage** — where models are saved (default: `/mnt/user/appdata/ollama-intel-gpu`).
   - **Ollama API Port** — default `11434`.
   - **OLLAMA_VULKAN** — leave `1` to use the Arc GPU.
   - **GGML_VK_VISIBLE_DEVICES** — leave blank unless you have multiple GPUs and need to pin one (e.g. `0`).
4. Click **Apply**. `/dev/dri` is passed through automatically.

### Verify It's Working

Open the container **Logs** from the Unraid **Docker** tab. On success you'll see a Vulkan device discovered, e.g.:

```text
msg="discovering available GPUs..."
msg="inference compute" id=0 library=vulkan name="Intel(R) Arc(tm) A380 Graphics" ...
```

If you only see `library=cpu`, the GPU was not detected — see [Troubleshooting](#troubleshooting).

### Use with Open WebUI

If you're running [Open WebUI](https://github.com/open-webui/open-webui), point it at this container:

- Set **OLLAMA_BASE_URL** in Open WebUI to `http://<UNRAID_IP>:11434`.
- Set `OLLAMA_ORIGINS=*` on this container to allow cross-origin requests.

## Install on Linux (Docker)

### Requirements

- Intel Arc GPU with `i915` or `xe` loaded on the host and `/dev/dri` present.
- The image ships its own Vulkan driver, so the host does not need Mesa installed — but the host kernel must expose the GPU.

### Docker Run

```bash
docker run -d \
  --name ollama-intel-gpu \
  --device=/dev/dri \
  -p 11434:11434 \
  -v ollama-data:/root/.ollama \
  -e OLLAMA_VULKAN=1 \
  ollama-intel-gpu:latest
```

### Pull and run qwen3-vl:4b

```bash
docker exec -it ollama-intel-gpu ollama run qwen3-vl:4b
```

`qwen3-vl` is a vision model, so you can reference an image path in the prompt:

```bash
docker exec -it ollama-intel-gpu ollama run qwen3-vl:4b "Describe this image: /root/.ollama/test.jpg"
```

### Verify GPU Detection

```bash
docker exec -it ollama-intel-gpu vulkaninfo --summary   # should list the Intel Arc device
docker logs ollama-intel-gpu                            # look for library=vulkan
```

## Environment Variables

| Variable | Default | Description |
| --- | --- | --- |
| `OLLAMA_HOST` | `0.0.0.0:11434` | API listen address |
| `OLLAMA_VULKAN` | `1` | Enable Vulkan (Intel Arc) acceleration. `0` forces CPU |
| `GGML_VK_VISIBLE_DEVICES` | (unset) | Pin a specific Vulkan GPU by numeric id when multiple exist |
| `OLLAMA_NUM_PARALLEL` | `1` | Parallel requests (raise only with more VRAM) |
| `OLLAMA_KEEP_ALIVE` | `5m` | How long to keep a model in VRAM (`-1` = forever) |
| `OLLAMA_ORIGINS` | (unset) | Set to `*` for Open WebUI / CORS access |

## Testing the API

```bash
# Health check
curl http://localhost:11434/

# List models
curl http://localhost:11434/api/tags

# Generate
curl http://localhost:11434/api/generate -d '{
  "model": "qwen3-vl:4b",
  "prompt": "Hello!",
  "stream": false
}'
```

## Troubleshooting

### Logs show `library=cpu` only

- Confirm `/dev/dri` is passed: `docker exec -it ollama-intel-gpu ls -l /dev/dri` should list `renderD128` (and `card*`).
- Confirm Vulkan sees the GPU: `docker exec -it ollama-intel-gpu vulkaninfo --summary`. If no Intel device appears, the host kernel driver isn't exposing the GPU — check `i915`/`xe` on the host.
- Ensure `OLLAMA_VULKAN=1` (the log's `server config` line should show `OLLAMA_VULKAN:true`).

### Multiple GPUs / wrong GPU picked

- Set `GGML_VK_VISIBLE_DEVICES` to the numeric id of the Arc GPU shown in the logs.

### VRAM reported as `0 B`

- Vulkan needs elevated capability to read available VRAM. This container runs as root, which satisfies it; if you drop privileges, Ollama falls back to approximate sizing (still functional).

## Build locally

```bash
docker build -t ollama-intel-gpu:latest .
# Pin a different Ollama version:
docker build --build-arg OLLAMA_VERSION=0.33.2 -t ollama-intel-gpu:latest .
```

## What's Inside

- **Base:** Ubuntu 24.04
- **Ollama:** official `linux-amd64` release (checksum-verified at build), Vulkan backend bundled
- **Intel GPU driver:** Mesa Vulkan driver (ANV) via `mesa-vulkan-drivers`
