#!/usr/bin/env bash
set -euo pipefail

# ---- Config ----
NAME="trtllm"
IMAGE="nvcr.io/nvidia/tensorrt-llm/release:spark-single-gpu-dev"
MODEL_HANDLE="${MODEL_HANDLE:-nvidia/Llama-3.1-8B-Instruct-FP4}"  # accept license on HF first
HOST_PORT="${HOST_PORT:-14000}"
CONTAINER_PORT="${CONTAINER_PORT:-8355}"
NET_NAME="${NET_NAME:-ai-net}"
HF_TOKEN="SET HUGGING FACE TOKEN HERE TO ACCESS GATED MODELS"   # export HF_TOKEN=hf_xxx or set here

# Persist HF downloads (one-time)
HF_VOL="trtllm-hf"

started_by_script=0
cleanup(){ if [[ "$started_by_script" == "1" ]]; then echo "Stopping ${NAME}..."; docker stop "${NAME}" >/dev/null 2>&1 || true; fi; }
trap cleanup INT TERM HUP QUIT EXIT

docker info >/dev/null 2>&1 || { echo "Docker not available"; exit 1; }
docker network ls --format '{{.Name}}' | grep -qx "$NET_NAME" || docker network create "$NET_NAME" >/dev/null
docker image inspect "$IMAGE" >/dev/null 2>&1 || docker pull "$IMAGE" >/dev/null

# Env passthrough
ENV_ARGS=()
[[ -n "$HF_TOKEN" ]] && ENV_ARGS+=( -e HF_TOKEN="$HF_TOKEN" -e HUGGING_FACE_HUB_TOKEN="$HF_TOKEN" )
ENV_ARGS+=( -e MODEL_HANDLE="$MODEL_HANDLE" )

if docker ps -q -f name=^${NAME}$ -f status=running | grep -q .; then
  echo "Container already running"
elif docker ps -aq -f name=^${NAME}$ | grep -q .; then
  echo "Starting container..."
  docker start "${NAME}" >/dev/null
  started_by_script=1
  docker network connect "${NET_NAME}" "${NAME}" >/dev/null 2>&1 || true
else
  echo "Creating container..."
  docker run -d --gpus all \
    --ipc=host --shm-size=16g \
    --ulimit memlock=-1 --ulimit stack=67108864 \
    --network "$NET_NAME" \
    --restart unless-stopped \
    -p 0.0.0.0:${HOST_PORT}:${CONTAINER_PORT} \
    -v ${HF_VOL}:/root/.cache/huggingface \
    "${ENV_ARGS[@]}" \
    --name "$NAME" "$IMAGE" \
    bash -lc '
      set -euo pipefail
      echo ">> Prefetching: $MODEL_HANDLE"
      if command -v hf >/dev/null 2>&1; then
        hf download "$MODEL_HANDLE"
      else
        echo "WARN: hf CLI not found; skipping prefetch"
      fi
      cat > /tmp/extra-llm-api-config.yml <<EOF
print_iter_log: false
kv_cache_config:
  dtype: "auto"
  free_gpu_memory_fraction: 0.9
cuda_graph_config:
  enable_padding: true
disable_overlap_scheduler: true
EOF
      echo ">> Starting TRT-LLM server on 0.0.0.0:'"${CONTAINER_PORT}"'"
      # 🔧 KEY FIX: bind to all interfaces so host IPv4 curl works
      exec trtllm-serve "$MODEL_HANDLE" \
        --max_batch_size 64 \
        --trust_remote_code \
        --host 0.0.0.0 \
        --port '"${CONTAINER_PORT}"' \
        --extra_llm_api_options /tmp/extra-llm-api-config.yml
    ' >/dev/null
  started_by_script=1
fi

echo "------------------------------------------------------"
echo "TRT-LLM (host)     : http://127.0.0.1:${HOST_PORT}/v1"
echo "TRT-LLM (in-net)   : http://${NAME}:${CONTAINER_PORT}/v1   (docker network: ${NET_NAME})"
echo "Model              : ${MODEL_HANDLE}"
echo "HF cache volume    : ${HF_VOL}"
echo "Try:"
echo "  curl -4sS http://127.0.0.1:${HOST_PORT}/v1/models | jq ."
echo "------------------------------------------------------"
docker logs -f --since=0s "${NAME}"
