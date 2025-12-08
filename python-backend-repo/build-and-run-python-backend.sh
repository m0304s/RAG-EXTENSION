#!/bin/bash
set -eux

# 설정 변수
PYTHON_BACKEND_IMAGE_NAME="hebees/python-backend"
PYTHON_BACKEND_CONTAINER="hebees-python-backend"
BUILD_NUMBER=1
TAG="${PYTHON_BACKEND_IMAGE_NAME}:local-${BUILD_NUMBER}"

# Docker 네트워크
APP_NETWORK_PROD="app-network-prod"
DB_NETWORK="db-network"

# python-backend-repo 디렉토리로 이동
cd /home/ssafy/S13P31S407/python-backend-repo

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
docker stop ${PYTHON_BACKEND_CONTAINER} || true
docker rm ${PYTHON_BACKEND_CONTAINER} || true

# 새 컨테이너 실행 (포트 노출 없음 - 내부 네트워크만 사용)
echo "🚀 새 컨테이너 실행 중..."
if [ -f .env ]; then
    docker run -d \
        --name ${PYTHON_BACKEND_CONTAINER} \
        --restart unless-stopped \
        --network ${APP_NETWORK_PROD} \
        --network ${DB_NETWORK} \
        --add-host storage-ragextension.apik.co.kr:172.20.0.5 \
        --dns 8.8.8.8 \
        --dns 8.8.4.4 \
        --dns 164.124.101.2 \
        --dns 168.126.63.1 \
        --dns-option ndots:1 \
        --dns-option timeout:5 \
        --dns-option attempts:3 \
        --dns-option use-vc \
        --env-file .env \
        "${TAG}"
else
    # .env 파일이 없으면 환경 변수를 직접 전달
    docker run -d \
        --name ${PYTHON_BACKEND_CONTAINER} \
        --restart unless-stopped \
        --network ${APP_NETWORK_PROD} \
        --network ${DB_NETWORK} \
        --add-host storage-ragextension.apik.co.kr:172.20.0.5 \
        --dns 8.8.8.8 \
        --dns 8.8.4.4 \
        --dns 164.124.101.2 \
        --dns 168.126.63.1 \
        --dns-option ndots:1 \
        --dns-option timeout:5 \
        --dns-option attempts:3 \
        --dns-option use-vc \
        --env DB_HOST=database-mysql \
        --env DB_PORT=3306 \
        --env DB_NAME=hebees-test \
        --env DB_USERNAME=s407test \
        --env DB_PASSWORD=q1w2e3r4 \
        --env MILVUS_PORT=19530 \
        --env MILVUS_HOST=database-milvus \
        "${TAG}"
fi

echo "✅ Python Backend 컨테이너 실행 완료!"
echo "📍 내부 네트워크 URL: http://${PYTHON_BACKEND_CONTAINER}:8000"
echo "📦 컨테이너 이름: ${PYTHON_BACKEND_CONTAINER}"
echo "🏷️  이미지 태그: ${TAG}"
echo "🔒 포트 노출 없음 - 내부 네트워크를 통해서만 접근 가능"
echo ""
echo "📋 컨테이너 로그 확인: docker logs -f ${PYTHON_BACKEND_CONTAINER}"
echo "🏥 헬스 체크 (내부 네트워크): docker exec ${PYTHON_BACKEND_CONTAINER} curl http://localhost:8000/health"