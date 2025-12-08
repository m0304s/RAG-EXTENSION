#!/bin/bash
set -eux

# 설정 변수
CROSS_ENCODER_IMAGE_NAME="hebees/cross-encoder"
CROSS_ENCODER_CONTAINER="hebees-cross-encoder"
BUILD_NUMBER=1
TAG="${CROSS_ENCODER_IMAGE_NAME}:local-${BUILD_NUMBER}"

# Docker 네트워크
APP_NETWORK_PROD="app-network-prod"
DB_NETWORK="db-network"

# cross-encoder-repo 디렉토리로 이동
cd /home/ssafy/S13P31S407/cross-encoder-repo

# .env 파일 확인
if [ -f .env ]; then
    echo "✅ .env 파일 확인 완료"
else
    echo "⚠️  .env 파일이 없습니다. 기본값을 사용합니다."
fi

# Docker 네트워크 확인/생성
docker network create ${APP_NETWORK_PROD} || true
docker network create ${DB_NETWORK} || true
echo "✅ Docker 네트워크 준비 완료"

# Docker 이미지 빌드
echo "🔨 Docker 이미지 빌드 중... (TAG: ${TAG})"
docker build -t "${TAG}" .

# 기존 컨테이너 중지 및 삭제
echo "🛑 기존 컨테이너 중지 및 삭제..."
docker stop ${CROSS_ENCODER_CONTAINER} || true
docker rm ${CROSS_ENCODER_CONTAINER} || true

# 새 컨테이너 실행 (포트 노출 없음 - 내부 네트워크만 사용)
echo "🚀 새 컨테이너 실행 중..."
if [ -f .env ]; then
    docker run -d \
        --name ${CROSS_ENCODER_CONTAINER} \
        --restart unless-stopped \
        --network ${APP_NETWORK_PROD} \
        --network ${DB_NETWORK} \
        --gpus all \
        --env-file .env \
        "${TAG}"
else
    # .env 파일이 없으면 환경 변수를 직접 전달
    docker run -d \
        --name ${CROSS_ENCODER_CONTAINER} \
        --restart unless-stopped \
        --network ${APP_NETWORK_PROD} \
        --network ${DB_NETWORK} \
        --gpus all \
        --env REDIS_HOST=database-redis \
        --env REDIS_PORT=6379 \
        "${TAG}"
fi

echo "✅ Cross Encoder 컨테이너 실행 완료!"
echo "📍 내부 네트워크 URL: http://${CROSS_ENCODER_CONTAINER}:8000"
echo "📦 컨테이너 이름: ${CROSS_ENCODER_CONTAINER}"
echo "🏷️  이미지 태그: ${TAG}"
echo "🔒 포트 노출 없음 - 내부 네트워크를 통해서만 접근 가능"
echo "🎮 GPU 지원 활성화 (--gpus all)"
echo ""
echo "📋 컨테이너 로그 확인: docker logs -f ${CROSS_ENCODER_CONTAINER}"
echo "🏥 헬스 체크 (내부 네트워크): docker exec ${CROSS_ENCODER_CONTAINER} curl http://localhost:8000/health"

