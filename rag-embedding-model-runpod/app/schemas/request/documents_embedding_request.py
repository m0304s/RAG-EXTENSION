"""
문서 임베딩 요청 스키마
"""
from typing import List
from pydantic import BaseModel, Field


class DocumentsEmbeddingRequest(BaseModel):
    """문서 임베딩 요청"""
    documents: List[str] = Field(..., description="임베딩할 문서 리스트")
    models: List[str] = Field(..., description="사용할 HuggingFace 모델 ID 리스트 (예: ['BAAI/bge-m3'])")