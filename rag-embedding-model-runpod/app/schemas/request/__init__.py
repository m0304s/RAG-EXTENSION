"""
Request schemas module
"""
from .documents_embedding_request import DocumentsEmbeddingRequest
from .query_embedding_request import QueryEmbeddingRequest
from .image_embedding_request import ImageEmbeddingRequest

__all__ = [
    "DocumentsEmbeddingRequest",
    "QueryEmbeddingRequest",
    "ImageEmbeddingRequest",
]