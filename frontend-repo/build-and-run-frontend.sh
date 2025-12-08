#!/bin/bash
set -eux

# 설정
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

FE_IMAGE_NAME="rag-extension/frontend-app"
FE_CONTAINER="rag-extension-frontend"
APP_NETWORK="app-network-prod"
PORT="7443:80"
TAG="local-1"

# .env.production 파일 확인
if [ ! -f .env.production ]; then
    echo "❌ .env.production 파일이 없습니다."
    echo "   .env.production 파일을 생성하거나 기존 파일을 확인하세요."
    exit 1
fi

echo "=== Frontend Docker 빌드 및 실행 ==="
echo "이미지: ${FE_IMAGE_NAME}:${TAG}"
echo "컨테이너: ${FE_CONTAINER}"
echo "네트워크: ${APP_NETWORK}"
echo "포트: ${PORT}"
echo ""

# Docker 네트워크 생성 (없으면)
echo "1. Docker 네트워크 확인/생성"
docker network create ${APP_NETWORK} 2>/dev/null || echo "   네트워크 ${APP_NETWORK} 이미 존재"

# 기존 컨테이너 중지 및 삭제
echo ""
echo "2. 기존 컨테이너 중지 및 삭제"
docker stop ${FE_CONTAINER} 2>/dev/null || echo "   컨테이너 ${FE_CONTAINER} 없음"
docker rm ${FE_CONTAINER} 2>/dev/null || echo "   컨테이너 ${FE_CONTAINER} 삭제 완료"

# Docker 빌드 컨텍스트 준비
echo ""
echo "3. Docker 빌드 컨텍스트 준비"
rm -rf _docker_ctx
mkdir -p _docker_ctx

# 소스 파일 복사 (.env* 제외)
echo "   소스 파일 복사 중..."
tar -C . --no-same-owner -cf - \
    --exclude=.git \
    --exclude=_docker_ctx \
    --exclude=.env* \
    --exclude=node_modules \
    . | tar -C _docker_ctx -xf -

# .env.production 파일 복사
cp .env.production _docker_ctx/.env.production
echo "   ✅ .env.production 파일 복사 완료"

# Docker 이미지 빌드
echo ""
echo "4. Docker 이미지 빌드"
docker build -t "${FE_IMAGE_NAME}:${TAG}" \
    --build-arg MODE=production \
    _docker_ctx

# 최신 태그 추가
docker tag "${FE_IMAGE_NAME}:${TAG}" "${FE_IMAGE_NAME}:latest"

# 빌드 컨텍스트 정리
rm -rf _docker_ctx

# 컨테이너 실행
echo ""
echo "5. 컨테이너 실행"
docker run -d \
    --name ${FE_CONTAINER} \
    --restart unless-stopped \
    --network ${APP_NETWORK} \
    --publish ${PORT} \
    "${FE_IMAGE_NAME}:${TAG}"

# 컨테이너 상태 확인
echo ""
echo "6. 컨테이너 상태 확인"
sleep 2
docker ps | grep ${FE_CONTAINER} || echo "   ⚠️ 컨테이너가 실행되지 않았습니다."

echo ""
echo "✅ 완료!"
echo "   이미지: ${FE_IMAGE_NAME}:${TAG}"
echo "   컨테이너: ${FE_CONTAINER}"
echo "   포트: http://localhost:${PORT%:*} (내부 80)"
echo ""
echo "컨테이너 로그 확인: docker logs ${FE_CONTAINER}"
echo "컨테이너 중지: docker stop ${FE_CONTAINER}"
echo "컨테이너 삭제: docker rm ${FE_CONTAINER}"