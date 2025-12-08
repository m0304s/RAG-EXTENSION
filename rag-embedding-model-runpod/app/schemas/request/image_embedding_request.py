"""
이미지 임베딩 요청 스키마
"""
from typing import List
from pydantic import BaseModel, Field, HttpUrl


class ImageEmbeddingRequest(BaseModel):
    """이미지 임베딩 요청"""
    image_urls: List[HttpUrl] = Field(..., description="임베딩할 이미지 URL 리스트")
    models: List[str] = Field(..., description="사용할 HuggingFace 모델 ID 리스트 (예: ['clip-ViT-B-32', 'sentence-transformers/clip-ViT-B-32'])")