"""
쿼리 임베딩 요청 스키마
"""
from typing import List
from pydantic import BaseModel, Field


class QueryEmbeddingRequest(BaseModel):
    """쿼리 임베딩 요청"""
    query: str = Field(..., description="임베딩할 쿼리")
    models: List[str] = Field(..., description="사용할 HuggingFace 모델 ID 리스트 (예: ['BAAI/bge-m3'])")