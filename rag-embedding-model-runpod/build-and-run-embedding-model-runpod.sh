#!/bin/bash
set -eux

# ============================================================================
# RAG Embedding Model RunPod Docker 빌드 및 실행 스크립트
# ============================================================================

# 설정 변수
EMBEDDING_MODEL_RUNPOD_IMAGE_NAME="hebees/rag-embedding-model-runpod"
EMBEDDING_MODEL_RUNPOD_CONTAINER="hebees-rag-embedding-model-runpod"
BUILD_NUMBER=1
TAG="${EMBEDDING_MODEL_RUNPOD_IMAGE_NAME}:local-${BUILD_NUMBER}"

# Docker 네트워크
APP_NETWORK_PROD="app-network-prod"
DB_NETWORK="db-network"

# 볼륨 마운트 경로 (새로 마운트한 300GB 디스크 사용)
DOCKER_DATA_DIR="/mnt/docker-data"
CACHE_DIR="${DOCKER_DATA_DIR}/rag-embedding-model-runpod/cache"
LOGS_DIR="${DOCKER_DATA_DIR}/rag-embedding-model-runpod/logs"
BUILD_CACHE_DIR="${DOCKER_DATA_DIR}/docker-build-cache"
IMAGES_DIR="${DOCKER_DATA_DIR}/docker-images"

# 프로젝트 디렉토리
PROJECT_DIR="/home/ssafy/S13P31S407/rag-embedding-model-runpod"

# ============================================================================
# 함수 정의
# ============================================================================

# 에러 발생 시 종료
error_exit() {
    echo "❌ 오류: $1" >&2
    exit 1
}

# GPU 사용 가능 여부 확인
check_gpu() {
    if command -v nvidia-smi &> /dev/null; then
        echo "✅ NVIDIA GPU 감지됨"
        nvidia-smi --query-gpu=name,memory.total --format=csv,noheader | head -1
        return 0
    else
        echo "⚠️  NVIDIA GPU가 감지되지 않았습니다. CPU 모드로 실행됩니다."
        return 1
    fi
}

# 디렉토리 생성
create_directories() {
    echo "📁 필요한 디렉토리 생성 중..."
    sudo mkdir -p "${CACHE_DIR}" "${LOGS_DIR}" "${BUILD_CACHE_DIR}" "${IMAGES_DIR}" || error_exit "디렉토리 생성 실패"
    sudo chown -R $(id -u):$(id -g) "${DOCKER_DATA_DIR}/rag-embedding-model-runpod" "${BUILD_CACHE_DIR}" "${IMAGES_DIR}" || true
    # 권한 문제 해결을 위해 777 설정
    sudo chmod -R 777 "${DOCKER_DATA_DIR}/rag-embedding-model-runpod" || true
    echo "✅ 디렉토리 생성 완료"
}

# ============================================================================
# 메인 스크립트
# ============================================================================

echo "🚀 RAG Embedding Model RunPod 빌드 및 실행 시작"
echo "=========================================="

# 프로젝트 디렉토리로 이동
cd "${PROJECT_DIR}" || error_exit "프로젝트 디렉토리로 이동 실패: ${PROJECT_DIR}"

# .env 파일 확인
if [ -f .env ]; then
    echo "✅ .env 파일 확인 완료"
else
    echo "⚠️  .env 파일이 없습니다. 기본값을 사용합니다."
fi

# GPU 확인
HAS_GPU=0
if check_gpu; then
    HAS_GPU=1
fi

# 디렉토리 생성
create_directories

# Docker 네트워크 확인/생성
echo "🌐 Docker 네트워크 준비 중..."
docker network create ${APP_NETWORK_PROD} 2>/dev/null || echo "  네트워크 ${APP_NETWORK_PROD} 이미 존재"
docker network create ${DB_NETWORK} 2>/dev/null || echo "  네트워크 ${DB_NETWORK} 이미 존재"
echo "✅ Docker 네트워크 준비 완료"

# Docker 이미지 빌드 (빌드 캐시를 새 디스크에 저장)
echo ""
echo "🔨 Docker 이미지 빌드 중... (TAG: ${TAG})"
echo "   빌드 캐시: ${BUILD_CACHE_DIR}"
echo "----------------------------------------"

# 빌드 캐시 디렉토리 생성
mkdir -p "${BUILD_CACHE_DIR}/rag-embedding-model-runpod"

# 빌드 캐시를 새 디스크에 저장하면서 빌드 (BuildKit 활성화)
if DOCKER_BUILDKIT=1 docker build \
    --cache-from type=local,src="${BUILD_CACHE_DIR}/rag-embedding-model-runpod" \
    --cache-to type=local,dest="${BUILD_CACHE_DIR}/rag-embedding-model-runpod",mode=max \
    -t "${TAG}" .; then
    echo "✅ Docker 이미지 빌드 완료"
    echo "   ✅ 빌드 캐시가 ${BUILD_CACHE_DIR}에 저장되었습니다."
else
    # 빌드 캐시 옵션이 실패하면 일반 빌드 시도
    echo "⚠️  빌드 캐시 옵션 실패, 일반 빌드로 재시도..."
    if docker build -t "${TAG}" .; then
        echo "✅ Docker 이미지 빌드 완료 (캐시 없이)"
    else
        error_exit "Docker 이미지 빌드 실패"
    fi
fi

# 기존 컨테이너 중지 및 삭제
echo ""
echo "🛑 기존 컨테이너 정리 중..."
if docker ps -a --format '{{.Names}}' | grep -q "^${EMBEDDING_MODEL_RUNPOD_CONTAINER}$"; then
    docker stop ${EMBEDDING_MODEL_RUNPOD_CONTAINER} 2>/dev/null || true
    docker rm ${EMBEDDING_MODEL_RUNPOD_CONTAINER} 2>/dev/null || true
    echo "✅ 기존 컨테이너 제거 완료"
else
    echo "  기존 컨테이너 없음"
fi

# 새 컨테이너 실행
echo ""
echo "🚀 새 컨테이너 실행 중..."
echo "----------------------------------------"

# GPU 옵션 설정
GPU_OPTION=""
if [ ${HAS_GPU} -eq 1 ]; then
    GPU_OPTION="--gpus all"
    echo "🎮 GPU 모드로 실행"
else
    echo "💻 CPU 모드로 실행"
fi

# 컨테이너 실행 명령어 구성
RUN_CMD="docker run -d \
    --name ${EMBEDDING_MODEL_RUNPOD_CONTAINER} \
    --restart unless-stopped \
    --network ${APP_NETWORK_PROD} \
    --network ${DB_NETWORK} \
    ${GPU_OPTION} \
    -v ${CACHE_DIR}:/app/cache/hf \
    -v ${LOGS_DIR}:/var/log/hebees \
    --shm-size=2g"

# .env 파일이 있으면 사용, 없으면 기본값
if [ -f .env ]; then
    RUN_CMD="${RUN_CMD} --env-file .env"
    echo "📄 .env 파일 사용"
else
    RUN_CMD="${RUN_CMD} \
        --env HOST=0.0.0.0 \
        --env PORT=8000 \
        --env LOGGING_LEVEL=INFO \
        --env MODEL_CACHE_SIZE=4 \
        --env BATCH_SIZE=16 \
        --env MAX_CONCURRENCY=2 \
        --env HF_HOME=/app/cache/hf \
        --env TRANSFORMERS_CACHE=/app/cache/hf"
    echo "📄 기본 환경 변수 사용"
fi

RUN_CMD="${RUN_CMD} \"${TAG}\""

# 컨테이너 실행
if eval ${RUN_CMD}; then
    echo "✅ 컨테이너 실행 완료"
else
    error_exit "컨테이너 실행 실패"
fi

# 컨테이너 상태 확인
sleep 2
if docker ps --format '{{.Names}}' | grep -q "^${EMBEDDING_MODEL_RUNPOD_CONTAINER}$"; then
    echo ""
    echo "=========================================="
    echo "✅ RAG Embedding Model RunPod 컨테이너 실행 완료!"
    echo "=========================================="
    echo ""
    echo "📦 컨테이너 정보:"
    echo "   이름: ${EMBEDDING_MODEL_RUNPOD_CONTAINER}"
    echo "   이미지: ${TAG}"
    echo "   상태: $(docker ps --filter name=${EMBEDDING_MODEL_RUNPOD_CONTAINER} --format '{{.Status}}')"
    echo ""
    echo "🌐 네트워크:"
    echo "   내부 URL: http://${EMBEDDING_MODEL_RUNPOD_CONTAINER}:8000"
    echo "   API 문서: http://${EMBEDDING_MODEL_RUNPOD_CONTAINER}:8000/docs"
    echo ""
    echo "💾 볼륨 마운트:"
    echo "   캐시: ${CACHE_DIR} -> /app/cache/hf"
    echo "   로그: ${LOGS_DIR} -> /var/log/hebees"
    echo ""
    echo "🔧 유용한 명령어:"
    echo "   로그 확인: docker logs -f ${EMBEDDING_MODEL_RUNPOD_CONTAINER}"
    echo "   상태 확인: docker ps | grep ${EMBEDDING_MODEL_RUNPOD_CONTAINER}"
    echo "   컨테이너 접속: docker exec -it ${EMBEDDING_MODEL_RUNPOD_CONTAINER} /bin/bash"
    echo "   헬스 체크: docker exec ${EMBEDDING_MODEL_RUNPOD_CONTAINER} curl -s http://localhost:8000/health || echo '서버 시작 중...'"
    echo ""
else
    error_exit "컨테이너가 실행되지 않았습니다. 로그를 확인하세요: docker logs ${EMBEDDING_MODEL_RUNPOD_CONTAINER}"
fi
