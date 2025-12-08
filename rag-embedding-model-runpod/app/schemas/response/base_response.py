"""
기본 응답 스키마
"""
from typing import Generic, TypeVar, Optional
from pydantic import BaseModel

T = TypeVar('T')

class Result(BaseModel, Generic[T]):
    """결과 데이터 래퍼"""
    data: Optional[T] = None
    pagination: Optional[dict] = None
    hasNext: Optional[bool] = None
    nextCursor: Optional[str] = None

class BaseResponse(BaseModel, Generic[T]):
    """기본 API 응답 스키마"""
    status: int
    code: str
    message: str
    isSuccess: bool
    result: Result[T]