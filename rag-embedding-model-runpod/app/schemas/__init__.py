"""
Schemas module
"""
from .request import (
    DocumentsEmbeddingRequest,
    QueryEmbeddingRequest,
    ImageEmbeddingRequest,
)
from .response import (
    BaseResponse,
    Result,
    DocumentsEmbeddingResponse,
    QueryEmbeddingResponse,
    ImageEmbeddingResponse,
)

__all__ = [
    # Request
    "DocumentsEmbeddingRequest",
    "QueryEmbeddingRequest",
    "ImageEmbeddingRequest",
    # Response
    "BaseResponse",
    "Result",
    "DocumentsEmbeddingResponse",
    "QueryEmbeddingResponse",
    "ImageEmbeddingResponse",
]