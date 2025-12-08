"""
Embedding API Controller
문서, 쿼리, 이미지 임베딩 엔드포인트 제공
"""
from fastapi import APIRouter, HTTPException, status

from app.core.settings import settings
from app.schemas.request import (
    DocumentsEmbeddingRequest,
    QueryEmbeddingRequest,
    ImageEmbeddingRequest,
)
from app.schemas.response import (
    DocumentsEmbeddingResponse,
    QueryEmbeddingResponse,
    ImageEmbeddingResponse,
    Result,
)
from app.processors.embedding_processors import (
    embed_documents_multi,
    embed_query_multi,
    embed_images_multi,
)

try:
    from loguru import logger
except:
    import logging
    logger = logging.getLogger()


router = APIRouter(
    prefix="/embedding",
    tags=["Embedding"]
)


@router.get("/health")
async def embedding_health():
    """Embedding 서비스 헬스체크"""
    return {
        "status": "healthy",
        "cache_size": settings.MODEL_CACHE_SIZE,
    }


@router.post("/documents", response_model=DocumentsEmbeddingResponse, status_code=200)
async def do_documents_embedding(request: DocumentsEmbeddingRequest):
    """
    문서 리스트를 임베딩 벡터로 변환
    
    - documents: 임베딩할 문서 리스트
    - models: 사용할 HuggingFace 모델 ID 리스트 (필수)
    """
    try:
        logger.info(f"/embedding/documents 호출됨 - 문서 수: {len(request.documents)}, 모델: {request.models}")
        
        # 여러 모델로 임베딩 수행
        results = embed_documents_multi(documents=request.documents, model_ids=request.models)
        
        # 실패한 모델이 있는지 확인
        failed_models = [model_id for model_id, result in results.items() if result is None]
        if failed_models:
            logger.warning(f"일부 모델 임베딩 실패: {failed_models}")
        
        return DocumentsEmbeddingResponse(
            status=200,
            code="SUCCESS",
            message="문서 임베딩 성공",
            isSuccess=True,
            result=Result(data={
                "embeddings": results,
                "count": len(request.documents),
                "models": request.models,
                "failed_models": failed_models if failed_models else None
            })
        )
    except Exception as e:
        logger.error(f"문서 임베딩 실패: {e}", exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail={
                "message": f"문서 임베딩 중 오류가 발생했습니다: {str(e)}",
                "code": "EMBEDDING_ERROR"
            }
        )


@router.post("/query", response_model=QueryEmbeddingResponse, status_code=200)
async def do_query_embedding(request: QueryEmbeddingRequest):
    """
    쿼리를 임베딩 벡터로 변환
    
    - query: 임베딩할 쿼리
    - models: 사용할 HuggingFace 모델 ID 리스트 (필수)
    """
    try:
        logger.info(f"/embedding/query 호출됨 - 쿼리: {request.query}, 모델: {request.models}")
        
        # 여러 모델로 임베딩 수행
        results = embed_query_multi(query=request.query, model_ids=request.models)
        
        # 실패한 모델이 있는지 확인
        failed_models = [model_id for model_id, result in results.items() if result is None]
        if failed_models:
            logger.warning(f"일부 모델 임베딩 실패: {failed_models}")
        
        return QueryEmbeddingResponse(
            status=200,
            code="SUCCESS",
            message="쿼리 임베딩 성공",
            isSuccess=True,
            result=Result(data={
                "embeddings": results,
                "models": request.models,
                "failed_models": failed_models if failed_models else None
            })
        )
    except Exception as e:
        logger.error(f"쿼리 임베딩 실패: {e}", exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail={
                "message": f"쿼리 임베딩 중 오류가 발생했습니다: {str(e)}",
                "code": "EMBEDDING_ERROR"
            }
        )

@router.post("/images", response_model=ImageEmbeddingResponse, status_code=200)
async def do_images_embedding(request: ImageEmbeddingRequest):
    """
    이미지 URL 리스트를 임베딩 벡터로 변환
    
    - image_urls: 임베딩할 이미지 URL 리스트
    - models: 사용할 HuggingFace 모델 ID 리스트 (필수, CLIP 모델 등)
    
    참고: 이미지 임베딩을 지원하는 모델만 사용 가능합니다 (예: CLIP 모델)
    """
    try:
        logger.info(f"/embedding/images 호출됨 - 이미지 수: {len(request.image_urls)}, 모델: {request.models}")
        
        # URL을 문자열로 변환
        image_urls = [str(url) for url in request.image_urls]
        
        # 여러 모델로 임베딩 수행
        results = embed_images_multi(image_urls=image_urls, model_ids=request.models)
        
        # 실패한 모델이 있는지 확인
        failed_models = [model_id for model_id, result in results.items() if result is None]
        if failed_models:
            logger.warning(f"일부 모델 임베딩 실패: {failed_models}")
        
        return ImageEmbeddingResponse(
            status=200,
            code="SUCCESS",
            message="이미지 임베딩 성공",
            isSuccess=True,
            result=Result(data={
                "embeddings": results,
                "count": len(request.image_urls),
                "models": request.models,
                "failed_models": failed_models if failed_models else None
            })
        )
    except Exception as e:
        logger.error(f"이미지 임베딩 실패: {e}", exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail={
                "message": f"이미지 임베딩 중 오류가 발생했습니다: {str(e)}",
                "code": "EMBEDDING_ERROR"
            }
        )