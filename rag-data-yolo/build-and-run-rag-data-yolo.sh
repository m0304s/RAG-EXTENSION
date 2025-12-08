#!/bin/bash
set -eux

# ============================================================================
# RAG Data YOLO Docker 빌드 및 실행 스크립트
# ============================================================================

# 설정 변수
RAG_DATA_YOLO_IMAGE_NAME="hebees/rag-data-yolo"
RAG_DATA_YOLO_CONTAINER="hebees-rag-data-yolo"
BUILD_NUMBER=1
TAG="${RAG_DATA_YOLO_IMAGE_NAME}:local-${BUILD_NUMBER}"

# Docker 네트워크
APP_NETWORK_PROD="app-network-prod"
DB_NETWORK="db-network"

# 볼륨 마운트 경로
DOCKER_DATA_DIR="/mnt/docker-data"
WORK_DIR="${DOCKER_DATA_DIR}/rag-data-yolo/work"
LOGS_DIR="${DOCKER_DATA_DIR}/rag-data-yolo/logs"
BUILD_CACHE_DIR="${DOCKER_DATA_DIR}/docker-build-cache"
IMAGES_DIR="${DOCKER_DATA_DIR}/docker-images"

# 프로젝트 디렉토리
PROJECT_DIR="/home/ssafy/S13P31S407/rag-data-yolo"

# ============================================================================
# 함수 정의
# ============================================================================

# 에러 발생 시 종료
error_exit() {
    echo "❌ 오류: $1" >&2
    exit 1
}

# GPU 사용 가능 여부 확인 (YOLO는 GPU 필수)
check_gpu() {
    if command -v nvidia-smi &> /dev/null; then
        echo "✅ NVIDIA GPU 감지됨"
        nvidia-smi --query-gpu=name,memory.total --format=csv,noheader | head -1
        return 0
    else
        echo "❌ NVIDIA GPU가 감지되지 않았습니다!"
        echo "   YOLO 모델은 GPU를 권장합니다. CPU 모드로 실행할 수 있지만 성능이 크게 저하됩니다."
        return 1
    fi
}

# 디렉토리 생성
create_directories() {
    echo "📁 필요한 디렉토리 생성 중..."
    sudo mkdir -p "${WORK_DIR}" "${LOGS_DIR}" "${BUILD_CACHE_DIR}" "${IMAGES_DIR}" || error_exit "디렉토리 생성 실패"
    sudo chown -R $(id -u):$(id -g) "${DOCKER_DATA_DIR}/rag-data-yolo" "${BUILD_CACHE_DIR}" "${IMAGES_DIR}" || true
    # 권한 문제 해결을 위해 777 설정
    sudo chmod -R 777 "${DOCKER_DATA_DIR}/rag-data-yolo" || true
    echo "✅ 디렉토리 생성 완료"
}

# 이미지를 새 디스크에 저장 (기존 이미지는 유지)
save_image_to_new_disk() {
    local image_tag="$1"
    if [ -z "$image_tag" ]; then
        return 1
    fi
    
    echo ""
    echo "💾 이미지를 새 디스크에 저장 중: ${image_tag}"
    local image_file="${IMAGES_DIR}/$(echo ${image_tag} | tr '/:' '_').tar.gz"
    
    # 이미지 저장 (압축)
    if docker save "${image_tag}" 2>/dev/null | gzip > "${image_file}"; then
        local size=$(du -h "${image_file}" 2>/dev/null | cut -f1)
        echo "✅ 이미지 저장 완료: ${image_file} (${size})"
        echo "   ℹ️  원본 이미지는 /var/lib/docker에 유지됩니다 (컨테이너 사용 중)"
        return 0
    else
        echo "⚠️  이미지 저장 실패 (계속 진행)"
        return 1
    fi
}

# ============================================================================
# 메인 스크립트
# ============================================================================

echo "🚀 RAG Data YOLO 빌드 및 실행 시작"
echo "=========================================="

# 프로젝트 디렉토리로 이동
cd "${PROJECT_DIR}" || error_exit "프로젝트 디렉토리로 이동 실패: ${PROJECT_DIR}"

# .env 파일 확인
if [ -f .env ]; then
    echo "✅ .env 파일 확인 완료"
else
    echo "⚠️  .env 파일이 없습니다. 기본값을 사용합니다."
fi

# GPU 확인 (YOLO는 GPU 권장)
HAS_GPU=0
if check_gpu; then
    HAS_GPU=1
else
    echo ""
    read -p "⚠️  GPU가 없습니다. CPU 모드로 계속하시겠습니까? (y/N): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        error_exit "GPU가 필요합니다. NVIDIA 드라이버를 설치하거나 GPU가 있는 서버를 사용하세요."
    fi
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
echo "   (이 작업은 시간이 걸릴 수 있습니다 - PyTorch CUDA 설치 포함)"
echo "   빌드 캐시: ${BUILD_CACHE_DIR}"
echo "----------------------------------------"

# 빌드 캐시 디렉토리 생성
mkdir -p "${BUILD_CACHE_DIR}/rag-data-yolo"

# 빌드 캐시를 새 디스크에 저장하면서 빌드 (BuildKit 활성화)
if DOCKER_BUILDKIT=1 docker build \
    --cache-from type=local,src="${BUILD_CACHE_DIR}/rag-data-yolo" \
    --cache-to type=local,dest="${BUILD_CACHE_DIR}/rag-data-yolo",mode=max \
    -t "${TAG}" .; then
    echo "✅ Docker 이미지 빌드 완료"
    echo "   ✅ 빌드 캐시가 ${BUILD_CACHE_DIR}에 저장되었습니다."
    
    # 이미지를 새 디스크에 저장 (원본은 유지)
    # save_image_to_new_disk "${TAG}"
else
    # 빌드 캐시 옵션이 실패하면 일반 빌드 시도
    echo "⚠️  빌드 캐시 옵션 실패, 일반 빌드로 재시도..."
    if docker build -t "${TAG}" .; then
        echo "✅ Docker 이미지 빌드 완료 (캐시 없이)"
        
        # 이미지를 새 디스크에 저장 (원본은 유지)
        # save_image_to_new_disk "${TAG}"
    else
        error_exit "Docker 이미지 빌드 실패"
    fi
fi

# 기존 컨테이너 중지 및 삭제
echo ""
echo "🛑 기존 컨테이너 정리 중..."
if docker ps -a --format '{{.Names}}' | grep -q "^${RAG_DATA_YOLO_CONTAINER}$"; then
    docker stop ${RAG_DATA_YOLO_CONTAINER} 2>/dev/null || true
    docker rm ${RAG_DATA_YOLO_CONTAINER} 2>/dev/null || true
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
    echo "⚠️  CPU 모드로 실행 (성능 저하)"
fi

# 컨테이너 실행 명령어 구성
RUN_CMD="docker run -d \
    --name ${RAG_DATA_YOLO_CONTAINER} \
    --restart unless-stopped \
    --network ${APP_NETWORK_PROD} \
    --network ${DB_NETWORK} \
    ${GPU_OPTION} \
    -v ${WORK_DIR}:/work \
    -v ${LOGS_DIR}:/var/log/hebees \
    --shm-size=2g"

# .env 파일이 있으면 사용, 없으면 기본값
if [ -f .env ]; then
    RUN_CMD="${RUN_CMD} --env-file .env"
    echo "📄 .env 파일 사용"
else
    RUN_CMD="${RUN_CMD} \
        --env HOST=0.0.0.0 \
        --env PORT=7002 \
        --env DEBUG=false \
        --env WORKERS=1 \
        --env WORK_DIR=/work \
        --env YOLO_DEVICE=${HAS_GPU:-auto} \
        --env YOLO_WEIGHTS=/weights/doclayout_yolo_docstructbench_imgsz1024.pt \
        --env YOLO_CONF=0.4 \
        --env MINIO_ENDPOINT=database-minio \
        --env MINIO_ACCESS_KEY=s407 \
        --env MINIO_SECRET_KEY=1q2w3e4r \
        --env MINIO_BUCKET_NAME=rag-data \
        --env MINIO_SECURE=false"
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
if docker ps --format '{{.Names}}' | grep -q "^${RAG_DATA_YOLO_CONTAINER}$"; then
    echo ""
    echo "=========================================="
    echo "✅ RAG Data YOLO 컨테이너 실행 완료!"
    echo "=========================================="
    echo ""
    echo "📦 컨테이너 정보:"
    echo "   이름: ${RAG_DATA_YOLO_CONTAINER}"
    echo "   이미지: ${TAG}"
    echo "   상태: $(docker ps --filter name=${RAG_DATA_YOLO_CONTAINER} --format '{{.Status}}')"
    echo ""
    echo "🌐 네트워크:"
    echo "   내부 URL: http://${RAG_DATA_YOLO_CONTAINER}:7002"
    echo "   API 문서: http://${RAG_DATA_YOLO_CONTAINER}:7002/docs"
    echo ""
    echo "💾 볼륨 마운트:"
    echo "   작업 디렉토리: ${WORK_DIR} -> /work"
    echo "   로그: ${LOGS_DIR} -> /var/log/hebees"
    echo ""
    if [ ${HAS_GPU} -eq 1 ]; then
        echo "🎮 GPU: 활성화됨"
    else
        echo "💻 GPU: 비활성화 (CPU 모드 - 성능 저하)"
    fi
    echo ""
    echo "🔧 유용한 명령어:"
    echo "   로그 확인: docker logs -f ${RAG_DATA_YOLO_CONTAINER}"
    echo "   상태 확인: docker ps | grep ${RAG_DATA_YOLO_CONTAINER}"
    echo "   컨테이너 접속: docker exec -it ${RAG_DATA_YOLO_CONTAINER} /bin/bash"
    echo "   헬스 체크: docker exec ${RAG_DATA_YOLO_CONTAINER} curl -s http://localhost:7002/health || echo '서버 시작 중...'"
    echo "   작업 디렉토리 확인: ls -lh ${WORK_DIR}"
    echo ""
else
    error_exit "컨테이너가 실행되지 않았습니다. 로그를 확인하세요: docker logs ${RAG_DATA_YOLO_CONTAINER}"
fi

