#!/usr/bin/env bash
set -euo pipefail
NAME="vllm"
IMAGE="nvcr.io/nvidia/vllm:25.09-py3"
MODEL="meta-llama/Llama-3.1-8B-Instruct"
HOST_PORT=13000
CONTAINER_PORT=9090
NET_NAME="ai-net"
HF_TOKEN="<SET YOUR HUGGING FACE TOKEN HERE TO ACCESS GATED MODELS>"

cleanup() {
  echo "Stopping ${NAME}..."
  docker stop "${NAME}" >/dev/null 2>&1 || true
}
trap cleanup INT TERM HUP QUIT EXIT

docker info >/dev/null 2>&1 || { echo "Docker not available"; exit 1; }

docker network ls --format '{{.Name}}' | grep -qx "${NET_NAME}" || docker network create "${NET_NAME}" >/dev/null

if ! docker image inspect "${IMAGE}" >/dev/null 2>&1; then
  echo "Pulling ${IMAGE} ..."
  docker pull "${IMAGE}" >/dev/null
fi

if docker ps -q -f name=^${NAME}$ -f status=running | grep -q .; then
  echo "Container already running"
elif docker ps -aq -f name=^${NAME}$ | grep -q .; then
  echo "Starting container..."
  docker start "${NAME}" >/dev/null
  started_by_script=1

  # ensure it is on the network (added)
  docker network connect "${NET_NAME}" "${NAME}" >/dev/null 2>&1 || true
else
  echo "Creating container..."
  docker run -d --gpus=all \
    --ipc=host --shm-size=16g \
    --network ai-net \
    -p 0.0.0.0:${HOST_PORT}:${CONTAINER_PORT} \
    -v vllm-cache:/root/.cache/huggingface \
    -v vllm-triton:/root/.triton \
    -e HUGGING_FACE_HUB_TOKEN="${HF_TOKEN}" \
    -e HF_HUB_ENABLE_HF_TRANSFER=1 \
    --name "${NAME}" "${IMAGE}" \
    bash -lc 'pip install -q --no-cache-dir hf_transfer && \
              exec vllm serve "'"${MODEL}"'" --host 0.0.0.0 --port "'"${CONTAINER_PORT}"'"'
fi

echo "vLLM serving on port ${HOST_PORT}"
docker logs -f --since=0s "${NAME}"
