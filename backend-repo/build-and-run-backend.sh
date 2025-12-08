#!/bin/bash
set -eux

# 설정 변수
BE_IMAGE_NAME="rag-extension/backend-app"
BE_CONTAINER="rag-extension-backend"
BUILD_NUMBER=1
TAG="${BE_IMAGE_NAME}:local-${BUILD_NUMBER}"

# Docker 네트워크
APP_NETWORK_PROD="app-network-prod"
DB_NETWORK="db-network"

# backend-repo 디렉토리로 이동
cd /home/ssafy/S13P31S407/backend-repo

# .env 파일 로드
if [ -f .env ]; then
    echo "✅ .env 파일 로드 중..."
    # .env 파일에서 주석과 빈 줄 제외하고 환경 변수로 export
    set -a
    source <(grep -v '^#' .env | grep -v '^$' | sed 's/^/export /')
    set +a
    echo "✅ .env 파일 로드 완료"
else
    echo "⚠️  .env 파일이 없습니다. 기본값을 사용합니다."
fi

# 기본값 설정 (환경 변수가 없을 경우)
DB_USERNAME=${DB_USERNAME:-"s407test"}
DB_PASSWORD=${DB_PASSWORD:-"q1w2e3r4"}
DB_NAME=${DB_NAME:-"hebees-test"}
REDIS_PASSWORD=${REDIS_PASSWORD:-"q1w2e3r4"}
MONGODB_DATABASE=${MONGODB_DATABASE:-"hebees"}
MONGODB_USERNAME=${MONGODB_USERNAME:-"s407"}
MONGODB_PASSWORD=${MONGODB_PASSWORD:-"1q2w3e4r"}
JWT_SECRET=${JWT_SECRET:-"your-jwt-secret-key-change-this"}
JWT_ACCESS_TOKEN_EXPIRATION=${JWT_ACCESS_TOKEN_EXPIRATION:-"3600000"}
JWT_REFRESH_TOKEN_EXPIRATION=${JWT_REFRESH_TOKEN_EXPIRATION:-"86400000"}
RUNPOD_API_KEY=${RUNPOD_API_KEY:-""}

echo "🔨 Docker 이미지 빌드 중... (TAG: ${TAG})"
docker build -t "${TAG}" .

# Docker 네트워크 확인/생성
docker network create ${APP_NETWORK_PROD} || true
docker network create ${DB_NETWORK} || true
echo "✅ Docker 네트워크 준비 완료"

# 기존 컨테이너 중지 및 삭제
echo "🛑 기존 컨테이너 중지 및 삭제..."
docker stop ${BE_CONTAINER} || true
docker rm ${BE_CONTAINER} || true

# 새 컨테이너 실행
echo "🚀 새 컨테이너 실행 중..."
docker run -d \
    --name ${BE_CONTAINER} \
    --restart unless-stopped \
    --network ${APP_NETWORK_PROD} \
    --network ${DB_NETWORK} \
    -v /var/run/docker.sock:/var/run/docker.sock \
    --env SPRING_PROFILES_ACTIVE=docker \
    --env DB_USERNAME="${DB_USERNAME}" \
    --env DB_PASSWORD="${DB_PASSWORD}" \
    --env DB_NAME="${DB_NAME}" \
    --env REDIS_PASSWORD="${REDIS_PASSWORD}" \
    --env MONGODB_DATABASE="${MONGODB_DATABASE}" \
    --env MONGODB_USERNAME="${MONGODB_USERNAME}" \
    --env MONGODB_PASSWORD="${MONGODB_PASSWORD}" \
    --env JWT_SECRET="${JWT_SECRET}" \
    --env JWT_ACCESS_TOKEN_EXPIRATION="${JWT_ACCESS_TOKEN_EXPIRATION}" \
    --env JWT_REFRESH_TOKEN_EXPIRATION="${JWT_REFRESH_TOKEN_EXPIRATION}" \
    --env RUNPOD_API_KEY="${RUNPOD_API_KEY}" \
    --publish 8080:8080 \
    "${TAG}"

echo "✅ 백엔드 컨테이너 실행 완료!"
echo "📍 API URL: http://localhost:8080/api/v1"
echo "📦 컨테이너 이름: ${BE_CONTAINER}"
echo "🏷️  이미지 태그: ${TAG}"
echo ""
echo "📋 컨테이너 로그 확인: docker logs -f ${BE_CONTAINER}"