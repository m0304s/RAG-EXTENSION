#!/bin/bash
set -eux

# 설정 변수
EXTRACT_IMAGE_NAME="hebees/extract"
EXTRACT_CONTAINER="hebees-extract"
BUILD_NUMBER=1
TAG="${EXTRACT_IMAGE_NAME}:local-${BUILD_NUMBER}"

# Docker 네트워크
APP_NETWORK_PROD="app-network-prod"
DB_NETWORK="db-network"

# extract-repo 디렉토리로 이동
cd /home/ssafy/S13P31S407/extract-repo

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
docker stop ${EXTRACT_CONTAINER} || true
docker rm ${EXTRACT_CONTAINER} || true

# 새 컨테이너 실행 (포트 노출 없음 - 내부 네트워크만 사용)
echo "🚀 새 컨테이너 실행 중..."
if [ -f .env ]; then
    docker run -d \
        --name ${EXTRACT_CONTAINER} \
        --restart unless-stopped \
        --network ${APP_NETWORK_PROD} \
        --network ${DB_NETWORK} \
        --add-host=host.docker.internal:host-gateway \
        --env-file .env \
        "${TAG}"
else
    # .env 파일이 없으면 환경 변수를 직접 전달
    docker run -d \
        --name ${EXTRACT_CONTAINER} \
        --restart unless-stopped \
        --network ${APP_NETWORK_PROD} \
        --network ${DB_NETWORK} \
        --add-host=host.docker.internal:host-gateway \
        --env DB_HOST=database-mysql \
        --env DB_PORT=3306 \
        --env DB_USERNAME=s407test \
        --env DB_PASSWORD=q1w2e3r4 \
        --env MINIO_HOST=minio-service \
        --env MINIO_PORT=9000 \
        --env MINIO_USERNAME=s407 \
        --env MINIO_PASSWORD=1q2w3e4r \
        --env REDIS_HOST=database-redis \
        --env REDIS_PORT=6379 \
        "${TAG}"
fi

echo "✅ Extract 컨테이너 실행 완료!"
echo "📍 내부 네트워크 URL: http://${EXTRACT_CONTAINER}:8000"
echo "📦 컨테이너 이름: ${EXTRACT_CONTAINER}"
echo "🏷️  이미지 태그: ${TAG}"
echo "🔒 포트 노출 없음 - 내부 네트워크를 통해서만 접근 가능"
echo ""
echo "📋 컨테이너 로그 확인: docker logs -f ${EXTRACT_CONTAINER}"
echo "🏥 헬스 체크 (내부 네트워크): docker exec ${EXTRACT_CONTAINER} curl http://localhost:8000/health"

