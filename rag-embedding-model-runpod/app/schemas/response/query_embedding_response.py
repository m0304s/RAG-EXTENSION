"""
쿼리 임베딩 응답 스키마
"""
from .base_response import BaseResponse, Result

class QueryEmbeddingResponse(BaseResponse[dict]):
    """쿼리 임베딩 응답"""
    pass