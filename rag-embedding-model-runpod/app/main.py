"""
FastAPI 애플리케이션 메인 모듈
"""
from contextlib import asynccontextmanager
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.core.settings import settings
from app.routers import embedding_controller

try:
    from loguru import logger
except:
    import logging
    logger = logging.getLogger()


@asynccontextmanager
async def lifespan(app: FastAPI):
    """
    애플리케이션 생명주기 이벤트 핸들러
    - 시작 시: 모델 사전 로드 (선택적)
    - 종료 시: 리소스 정리
    """
    # 시작 시
    logger.info(f"🚀 {settings.PROJECT_NAME} v{settings.VERSION} 시작")
    logger.info(f"📊 모델 캐시 크기: {settings.MODEL_CACHE_SIZE}")
    logger.info(f"🔧 디바이스 우선순위: CUDA > MPS > CPU")

    # HuggingFace 토큰 설정 (gated 모델 접근용)
    if settings.HF_TOKEN:
        try:
            import os
            os.environ["HF_TOKEN"] = settings.HF_TOKEN
            os.environ["HUGGING_FACE_HUB_TOKEN"] = settings.HF_TOKEN
            
            # huggingface_hub에 토큰 설정
            try:
                from huggingface_hub import login
                login(token=settings.HF_TOKEN, add_to_git_credential=False)
                logger.info("✅ HuggingFace 토큰 설정 완료")
            except Exception as e:
                logger.warning(f"⚠️ HuggingFace 로그인 실패: {e}")
        except Exception as e:
            logger.warning(f"⚠️ HuggingFace 토큰 설정 중 오류: {e}")
    else:
        logger.info("ℹ️ HuggingFace 토큰이 설정되지 않음 (public 모델만 사용 가능)")
    
    # 환경변수에서 사전 로드할 모델이 지정된 경우에만 로드
    preload_models = getattr(settings, 'PRELOAD_MODELS', None)
    if preload_models:
        try:
            from app.processors.embedding_processors import get_or_load_model
            logger.info(f"📦 사전 로드할 모델: {preload_models}")
            for model_id in preload_models:
                try:
                    get_or_load_model(model_id)
                    logger.info(f"✅ 모델 사전 로드 완료: {model_id}")
                except Exception as e:
                    logger.warning(f"⚠️ 모델 사전 로드 실패 ({model_id}): {e}")
        except Exception as e:
            logger.warning(f"⚠️ 모델 사전 로드 중 오류 발생: {e}")
    else:
        logger.info("📦 사전 로드할 모델 없음 (요청 시 로드)")
    
    yield
    
    # 종료 시
    logger.info(f"🛑 {settings.PROJECT_NAME} 종료 중...")
    try:
        from app.processors.embedding_processors import dispose_all_models
        dispose_all_models()
        logger.info("✅ 모든 모델 메모리 해제 완료")
    except Exception as e:
        logger.warning(f"⚠️ 모델 정리 중 오류 발생: {e}")


# FastAPI 앱 생성
app = FastAPI(
    title=settings.PROJECT_NAME,
    version=settings.VERSION,
    description="RAG Embedding Model Service - HuggingFace 모델 기반 임베딩 서비스",
    docs_url="/docs",
    redoc_url="/redoc",
    lifespan=lifespan,
)

# CORS 미들웨어 설정
if settings.CORS_ORIGINS:
    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.CORS_ORIGINS,
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )
    logger.info(f"🌐 CORS 설정: {settings.CORS_ORIGINS}")

# 라우터 등록
app.include_router(
    embedding_controller.router,
    prefix=settings.API_V1_STR,
)


@app.get("/")
async def root():
    """루트 엔드포인트"""
    return {
        "service": settings.PROJECT_NAME,
        "version": settings.VERSION,
        "status": "running",
        "docs": "/docs",
    }


@app.get("/health")
async def health():
    """헬스 체크 엔드포인트"""
    return {
        "status": "healthy",
        "service": settings.PROJECT_NAME,
        "version": settings.VERSION,
    }