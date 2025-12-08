#!/bin/bash
set -eux

# 설정 변수
GW_IMAGE_NAME="rag-extension/fastapi-gateway"
GW_CONTAINER="rag-extension-gw"
BUILD_NUMBER=1
TAG="${GW_IMAGE_NAME}:local-${BUILD_NUMBER}"

# Docker 네트워크
APP_NETWORK_PROD="app-network-prod"
DB_NETWORK="db-network"

# fastapi-gateway 디렉토리로 이동
cd /home/ssafy/S13P31S407/fastapi-gateway

# .env 파일 확인
if [ ! -f .env ]; then
    echo "❌ .env 파일이 없습니다!"
    echo "fastapi-gateway 디렉토리에 .env 파일을 생성해주세요."
    exit 1
fi

echo "✅ .env 파일 확인 완료"

# Docker 네트워크 확인/생성
docker network create ${APP_NETWORK_PROD} || true
docker network create ${DB_NETWORK} || true
echo "✅ Docker 네트워크 준비 완료"

# Docker 이미지 빌드
echo "🔨 Docker 이미지 빌드 중... (TAG: ${TAG})"
docker build -t "${TAG}" .

# 기존 컨테이너 중지 및 삭제
echo "🛑 기존 컨테이너 중지 및 삭제..."
docker stop ${GW_CONTAINER} || true
docker rm ${GW_CONTAINER} || true

# 새 컨테이너 실행
echo "🚀 새 컨테이너 실행 중..."
docker run -d \
    --name ${GW_CONTAINER} \
    --restart unless-stopped \
    --network ${APP_NETWORK_PROD} \
    --network ${DB_NETWORK} \
    --env-file .env \
    --publish 8000:8000 \
    "${TAG}"

echo "✅ FastAPI Gateway 컨테이너 실행 완료!"
echo "📍 API Gateway URL: http://localhost:8000"
echo "📦 컨테이너 이름: ${GW_CONTAINER}"
echo "🏷️  이미지 태그: ${TAG}"
echo ""
echo "📋 컨테이너 로그 확인: docker logs -f ${GW_CONTAINER}"