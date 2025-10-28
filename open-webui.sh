#!/usr/bin/env bash
set -euo pipefail
NAME="open-webui"
IMAGE="ghcr.io/open-webui/open-webui:ollama"
NET_NAME="ai-net"                             
VLLM_BASE_URL="http://vllm:9090/v1"  
TRTLLM_BASE_URL="http://trtllm:8355/v1"
OPENAI_KEY="DUMMY"                       # ← set if vLLM uses --api-key

started_by_script=0

cleanup() {
  if [[ "$started_by_script" == "1" ]]; then
    echo "Stopping ${NAME}..."
    docker stop "${NAME}" >/dev/null 2>&1 || true
  else
    echo "Not stopping ${NAME} (it wasn't started by this script)."
  fi
}

trap cleanup INT TERM HUP QUIT EXIT

docker info >/dev/null 2>&1 || { echo "Docker not available"; exit 1; }

# ensure the shared network exists (minimal addition)
docker network ls --format '{{.Name}}' | grep -qx "${NET_NAME}" || docker network create "${NET_NAME}" >/dev/null

if docker ps -q -f name=^${NAME}$ -f status=running | grep -q .; then
  echo "Container already running"
elif docker ps -aq -f name=^${NAME}$ | grep -q .; then
  echo "Starting container..."
  docker start "${NAME}" >/dev/null
  started_by_script=1
  # make sure it's on the network (in case it existed without it)
  docker network connect "${NET_NAME}" "${NAME}" >/dev/null 2>&1 || true
else
  echo "Creating container..."
  docker run -d -p 0.0.0.0:12000:8080 --gpus=all \
    --network "${NET_NAME}" \
    -v open-webui:/app/backend/data \
    -v open-webui-ollama:/root/.ollama \
    -e ENABLE_PERSISTENT_CONFIG=False \
    -e OPENAI_API_BASE_URLS="${VLLM_BASE_URL};${TRTLLM_BASE_URL}" \
    -e OPENAI_API_KEYS="${OPENAI_KEY};${OPENAI_KEY}" \
    --restart unless-stopped \
    --name "${NAME}" "${IMAGE}" >/dev/null
  started_by_script=1
fi

echo "Running on port 12000"
echo "Open WebUI will use ${VLLM_BASE_URL} (network: ${NET_NAME})"
docker logs -f --since=0s "${NAME}"

