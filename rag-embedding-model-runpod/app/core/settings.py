from typing import Optional
from pydantic import field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """애플리케이션 설정 클래스"""
    
    # API 설정
    API_V1_STR: str = "/api/v1"
    PROJECT_NAME: str = "RAG Embedding Model"
    VERSION: str = "1.0.0"
    
    # 서버 설정
    HOST: str = "0.0.0.0"
    PORT: int = 8000
    WORKERS: int = 1
    DEBUG: bool = False
    LOGGING_LEVEL: str = "INFO"
    
    # 모델 캐시 설정
    MODEL_CACHE_SIZE: int = 4  # LRU 캐시 최대 크기
    
    # 임베딩 설정
    BATCH_SIZE: int = 16
    
    # 동시성 제한 설정
    MAX_CONCURRENCY: int = 2
    WAIT_TIMEOUT_S: int = 0  # 0이면 즉시 거절
    
    # Hugging Face 캐시 경로
    HF_HOME: str = "./cache/hf"
    TRANSFORMERS_CACHE: str = "./cache/hf"
    
    # CORS 설정
    CORS_ORIGINS: list[str] = ["*"]
    
    # 사전 로드할 모델 (쉼표로 구분된 문자열 또는 리스트)
    PRELOAD_MODELS: Optional[list[str]] = None

    HF_TOKEN: Optional[str] = None  # HuggingFace 토큰 (gated 모델 접근용)
    
    @field_validator('PRELOAD_MODELS', mode='before')
    @classmethod
    def parse_preload_models(cls, v):
        """PRELOAD_MODELS를 파싱 (문자열 -> 리스트)"""
        if v is None:
            return None
        if isinstance(v, str):
            # 쉼표로 구분된 문자열을 리스트로 변환
            v = v.strip()
            if not v:
                return None
            # 쉼표로 분리하고 공백 제거
            models = [model.strip() for model in v.split(',') if model.strip()]
            return models if models else None
        if isinstance(v, list):
            return v
        return None
    
    @field_validator('CORS_ORIGINS', mode='before')
    @classmethod
    def parse_cors_origins(cls, v):
        """CORS_ORIGINS를 파싱"""
        if isinstance(v, str):
            # JSON 배열 형식인지 확인
            if v.startswith('[') and v.endswith(']'):
                import json
                try:
                    return json.loads(v)
                except:
                    pass
            # 쉼표로 구분된 문자열
            return [origin.strip() for origin in v.split(',') if origin.strip()]
        return v
    
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        case_sensitive=True,
        extra="ignore"
    )


settings = Settings()