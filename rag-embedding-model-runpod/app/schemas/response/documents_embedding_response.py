"""
문서 임베딩 응답 스키마
"""
from .base_response import BaseResponse, Result

class DocumentsEmbeddingResponse(BaseResponse[dict]):
    """문서 임베딩 응답"""
    pass