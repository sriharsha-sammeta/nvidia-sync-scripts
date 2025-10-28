# NVIDIA Sync Scripts

Docker deployment scripts for running Open WebUI with NVIDIA LLM inference backends (vLLM or TensorRT-LLM) on a unified network.

## Overview

This system allows you to run Open WebUI with your choice of NVIDIA-accelerated LLM serving backend:

- **vLLM** - Fast LLM inference using PagedAttention
- **TensorRT-LLM** - Optimized inference with FP4 quantization
- **Open WebUI** - Web interface that connects to either backend

All services run in Docker containers on a shared `ai-net` network for seamless communication.

## Prerequisites

- Docker with GPU support
- NVIDIA GPU with appropriate drivers
- NVIDIA Container Toolkit
- Hugging Face account and token (for gated models)

## Quick Start

### Option 1: Using vLLM

1. **Configure your Hugging Face token** in `vllm.sh`:
   ```bash
   HF_TOKEN="your_hf_token_here"
   ```

2. **Start vLLM backend**:
   ```bash
   ./vllm.sh
   ```
   Serves on: `http://localhost:13000`

3. **Start Open WebUI** (in another terminal):
   ```bash
   ./open-webui.sh
   ```
   Access at: `http://localhost:12000`

### Option 2: Using TensorRT-LLM

1. **Configure your Hugging Face token** in `trtllm.sh`:
   ```bash
   HF_TOKEN="your_hf_token_here"
   ```

2. **Start TensorRT-LLM backend**:
   ```bash
   ./trtllm.sh
   ```
   Serves on: `http://localhost:14000`

3. **Start Open WebUI** (in another terminal):
   ```bash
   ./open-webui.sh
   ```
   Access at: `http://localhost:12000`

### Using Both Backends Simultaneously

You can run both vLLM and TensorRT-LLM at the same time. Open WebUI will detect both backends and let you choose between them in the interface.

## Configuration

### vllm.sh

| Variable | Default | Description |
|----------|---------|-------------|
| `MODEL` | `meta-llama/Llama-3.1-8B-Instruct` | Model to serve |
| `HOST_PORT` | `13000` | Port on host machine |
| `CONTAINER_PORT` | `9090` | Port inside container |
| `HF_TOKEN` | - | Hugging Face token (required) |

### trtllm.sh

| Variable | Default | Description |
|----------|---------|-------------|
| `MODEL_HANDLE` | `nvidia/Llama-3.1-8B-Instruct-FP4` | Model to serve |
| `HOST_PORT` | `14000` | Port on host machine |
| `CONTAINER_PORT` | `8355` | Port inside container |
| `HF_TOKEN` | - | Hugging Face token (required) |

### open-webui.sh

| Variable | Default | Description |
|----------|---------|-------------|
| `VLLM_BASE_URL` | `http://vllm:9090/v1` | vLLM API endpoint |
| `TRTLLM_BASE_URL` | `http://trtllm:8355/v1` | TensorRT-LLM API endpoint |

## Network Architecture

```
┌─────────────────┐
│   Open WebUI    │  Port 12000
│  (localhost)    │
└────────┬────────┘
         │
    ai-net network
         │
    ┌────┴─────┐
    │          │
┌───▼──┐   ┌──▼────┐
│ vLLM │   │TRT-LLM│
│ :9090│   │ :8355 │
└──────┘   └───────┘
Port 13000  Port 14000
```

## Testing

Verify vLLM is running:
```bash
curl http://localhost:13000/v1/models
```

Verify TensorRT-LLM is running:
```bash
curl http://localhost:14000/v1/models
```

## How It Works

1. Scripts create a shared Docker network (`ai-net`)
2. Backend containers join the network with service names (`vllm`, `trtllm`)
3. Open WebUI connects to backends using internal DNS
4. All services restart automatically unless stopped manually
5. Scripts handle cleanup on exit (Ctrl+C)

## Troubleshooting

**Model access denied:**
- Accept the model license on Hugging Face
- Set a valid `HF_TOKEN` in the script

**GPU not found:**
```bash
docker run --rm --gpus all nvidia/cuda:12.0-base nvidia-smi
```

**Port conflicts:**
```bash
lsof -i :12000  # Open WebUI
lsof -i :13000  # vLLM
lsof -i :14000  # TensorRT-LLM
```

## Cleanup

Stop and remove all containers:
```bash
docker stop open-webui vllm trtllm
docker rm open-webui vllm trtllm
```

Remove persistent data:
```bash
docker volume rm open-webui open-webui-ollama vllm-cache vllm-triton trtllm-hf
docker network rm ai-net
```

## License

See individual component licenses:
- [vLLM](https://github.com/vllm-project/vllm)
- [TensorRT-LLM](https://github.com/NVIDIA/TensorRT-LLM)
- [Open WebUI](https://github.com/open-webui/open-webui)
