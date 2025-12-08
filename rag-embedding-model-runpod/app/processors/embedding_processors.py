"""
Embedding Processor
문서, 쿼리를 벡터로 변환하는 핵심 로직
HuggingFace 모델 ID를 직접 받아서 사용
"""

from typing import List, Dict, Optional, Union
from app.core.settings import settings
from cachetools import LRUCache
import torch
import gc
import threading

try:
    from loguru import logger
except:
    import logging
    logger = logging.getLogger(__name__)

# 모델 캐시 (LRU, 최대 2개) - 키: HuggingFace 모델 ID
_MODEL_CACHE = LRUCache(maxsize=settings.MODEL_CACHE_SIZE)
_MODEL_LOCK = threading.Lock()

# 모델 타입 추적 (dense: SentenceTransformer, sparse: SPLADE)
_MODEL_TYPES: Dict[str, str] = {}

def get_device() -> str:
    """
    사용 가능한 디바이스를 우선순위에 따라 선택
    우선순위: CUDA > MPS > CPU
    
    Returns:
        디바이스 문자열 ("cuda", "mps", "cpu")
    """
    if torch.cuda.is_available():
        logger.debug("[EMBEDDING] CUDA 사용 가능, CUDA 디바이스 선택")
        return "cuda"
    if hasattr(torch.backends, 'mps') and torch.backends.mps.is_available():
        logger.debug("[EMBEDDING] MPS 사용 가능, MPS 디바이스 선택")
        return "mps"
    logger.debug("[EMBEDDING] CPU 디바이스 사용")
    return "cpu"

def _is_splade_model(model_id: str) -> bool:
    """
    모델 ID가 SPLADE 모델인지 확인
    
    Args:
        model_id: HuggingFace 모델 ID
        
    Returns:
        SPLADE 모델 여부
    """
    splade_keywords = ["splade", "sparse", "naver/splade"]
    return any(keyword.lower() in model_id.lower() for keyword in splade_keywords)

def _load_splade_model(model_id: str, device: str):
    """
    SPLADE 모델을 transformers로 직접 로드
    
    Args:
        model_id: HuggingFace 모델 ID
        device: 사용할 디바이스
        
    Returns:
        (tokenizer, model) 튜플
    """
    try:
        from transformers import AutoTokenizer, AutoModelForMaskedLM
        
        logger.info(f"[SPLADE] Loading model: {model_id}")
        tokenizer = AutoTokenizer.from_pretrained(model_id)
        model = AutoModelForMaskedLM.from_pretrained(model_id)
        model.to(device)
        model.eval()
        logger.info(f"[SPLADE] Model loaded successfully")
        return tokenizer, model
    except Exception as e:
        logger.error(f"[SPLADE] Failed to load model: {str(e)}")
        raise

def _embed_splade(tokenizer, model, texts: List[str], device: str) -> List[List[float]]:
    """
    SPLADE 모델로 sparse embedding 생성
    
    Args:
        tokenizer: SPLADE tokenizer
        model: SPLADE model
        texts: 임베딩할 텍스트 리스트
        device: 사용할 디바이스
        
    Returns:
        Sparse embedding 리스트 (vocabulary size만큼의 벡터)
    """
    embeddings = []

    for text in texts:
        with torch.inference_mode():
            inputs = tokenizer(
                text,
                return_tensors="pt",
                padding=True,
                truncation=True,
                max_length=512,
            ).to(device)

            # 모델 추론
            outputs = model(**inputs)

            # SPLADE sparse embedding 생성 (ReLU + log(1 + x))
            logits = outputs.logits  # shape: (batch_size, seq_len, vocab_size)
            relu_log = torch.log(1 + torch.relu(logits))
            
            # 각 토큰 위치에서 최대값을 취하여 sparse vector 생성
            # shape: (batch_size, seq_len, vocab_size) -> (batch_size, vocab_size)
            sparse_vec = torch.max(relu_log, dim=1)[0]
            
            # 배치가 1개인 경우 (1, vocab_size) -> (vocab_size)
            if sparse_vec.dim() > 1:
                sparse_vec = sparse_vec.squeeze(0)

            # CPU로 이동 후 numpy 변환
            sparse_vec = sparse_vec.cpu().numpy()
            embeddings.append(sparse_vec.tolist())
    return embeddings

def get_or_load_model(model_id: str) -> Union[object, tuple]:
    """
    모델을 캐시에서 가져오거나 새로 로드
    SentenceTransformer 실패 시 SPLADE로 fallback
    
    Args:
        model_id: HuggingFace 모델 ID
        
    Returns:
        SentenceTransformer 인스턴스 또는 (tokenizer, model) 튜플
    """
    logger.debug(f"[EMBEDDING] 모델을 불러옵니다: {model_id}")

    with _MODEL_LOCK:
        cached = _MODEL_CACHE.get(model_id)
        if cached is not None:
            logger.debug(f"[EMBEDDING] 캐시에서 모델을 가져왔습니다: {model_id}")
            return cached

        logger.debug(f"[EMBEDDING] 모델이 캐시에 없습니다: {model_id}")

        # 캐시가 가득 차면 가장 오래된 모델 제거
        if len(_MODEL_CACHE) >= _MODEL_CACHE.maxsize:
            logger.debug("[EMBEDDING] 캐시가 가득 찼습니다. 가장 오래된 모델을 제거합니다.")
            old_id, old_model = _MODEL_CACHE.popitem()
            dispose_model(old_id, old_model)

        device = get_device()
        logger.debug(f"[EMBEDDING] 선택된 디바이스: {device}")

        # SentenceTransformer 모델 로드 시도
        try:
            from sentence_transformers import SentenceTransformer
            model = SentenceTransformer(model_id, device=device)
            logger.info(f"[EMBEDDING] 모델 로드 완료 (SentenceTransformer): {model_id} on {device}")
            
            # 캐시에 저장
            _MODEL_CACHE[model_id] = model
            _MODEL_TYPES[model_id] = "dense"
            return model
        except Exception as e:
            logger.warning(f"[EMBEDDING] SentenceTransformer 로드 실패: {e}")
            
            # SPLADE 모델인지 확인하거나, SPLADE로 fallback 시도
            if _is_splade_model(model_id):
                logger.info(f"[EMBEDDING] SPLADE 모델로 인식, transformers로 로드 시도: {model_id}")
            else:
                logger.info(f"[EMBEDDING] SentenceTransformer 실패, SPLADE로 fallback 시도: {model_id}")
            
            try:
                tokenizer, model = _load_splade_model(model_id, device)

                # 캐시에 저장
                _MODEL_CACHE[model_id] = (tokenizer, model)
                _MODEL_TYPES[model_id] = "sparse"
                logger.info(f"[EMBEDDING] 모델 로드 완료 (SPLADE): {model_id} on {device}")
                return (tokenizer, model)
            except Exception as e2:
                logger.error(f"[EMBEDDING] SPLADE 로드도 실패: {e2}")
                raise Exception(f"모델 로드 실패 (SentenceTransformer: {e}, SPLADE: {e2})")

def embed_documents(documents: List[str], model_id: str) -> List[List[float]]:
    """
    문서 리스트를 임베딩 벡터로 변환
    
    Args:
        documents: 임베딩할 문서 리스트
        model_id: HuggingFace 모델 ID (필수)
        
    Returns:
        임베딩 벡터 리스트
    """
    logger.debug(f"[EMBEDDING] 문서 그룹 임베딩, 문서 수: {len(documents)}, 모델: {model_id}")

    model_or_tuple = get_or_load_model(model_id)
    model_type = _MODEL_TYPES.get(model_id, "dense")
    device = get_device()

    try:
        if model_type == "sparse":
            tokenizer, model = model_or_tuple
            return _embed_splade(tokenizer, model, documents, device)
        else:
            # SentenceTransformer 모델
            model = model_or_tuple
            with torch.inference_mode():
                embeddings = model.encode(
                    sentences=documents,
                    batch_size=settings.BATCH_SIZE,
                    device=model.device,
                    convert_to_numpy=True,
                    show_progress_bar=False,
                )
                return embeddings.tolist()

    finally:
        pass

def embed_query(query: str, model_id: str) -> List[float]:
    """
    쿼리를 임베딩 벡터로 변환
    
    Args:
        query: 임베딩할 쿼리
        model_id: HuggingFace 모델 ID (필수)
        
    Returns:
        임베딩 벡터
    """
    logger.debug(f"[EMBEDDING] 쿼리 임베딩, 쿼리: {query}, 모델: {model_id}")
    
    model_or_tuple = get_or_load_model(model_id)
    model_type = _MODEL_TYPES.get(model_id, "dense")
    device = get_device()

    try:
        if model_type == "sparse":
            # SPLADE 모델
            tokenizer, model = model_or_tuple
            embeddings = _embed_splade(tokenizer, model, [query], device)
            return embeddings[0]
        else:
            # SentenceTransformer 모델
            model = model_or_tuple
            with torch.inference_mode():
                vec = model.encode(
                    sentences=[query],
                    batch_size=1,
                    device=model.device,
                    convert_to_numpy=True,
                    show_progress_bar=False,
                )
                return vec[0].tolist()
    finally:
        pass

def embed_documents_multi(documents: List[str], model_ids: List[str]) -> Dict[str, List[List[float]]]:
    """
    여러 모델로 문서 리스트를 임베딩 벡터로 변환
    
    Args:
        documents: 임베딩할 문서 리스트
        model_ids: 사용할 HuggingFace 모델 ID 리스트 (필수)
    
    Returns:
        {모델_ID: 임베딩_리스트} 형태의 딕셔너리
    """
    logger.debug(f"[EMBEDDING] 문서 그룹 임베딩 (다중 모델), 문서 수: {len(documents)}, 모델: {model_ids}")
    
    results = {}
    for model_id in model_ids:
        try:
            embeddings = embed_documents(documents=documents, model_id=model_id)
            results[model_id] = embeddings
        except Exception as e:
            logger.error(f"모델 '{model_id}'로 문서 임베딩 실패: {e}")
            results[model_id] = None
    
    return results

def embed_query_multi(query: str, model_ids: List[str]) -> Dict[str, List[float]]:
    """
    여러 모델로 쿼리를 임베딩 벡터로 변환
    
    Args:
        query: 임베딩할 쿼리
        model_ids: 사용할 HuggingFace 모델 ID 리스트 (필수)
    
    Returns:
        {모델_ID: 임베딩_벡터} 형태의 딕셔너리
    """
    logger.debug(f"[EMBEDDING] 쿼리 임베딩 (다중 모델), 쿼리: {query}, 모델: {model_ids}")
    
    results = {}
    for model_id in model_ids:
        try:
            embedding = embed_query(query=query, model_id=model_id)
            results[model_id] = embedding
        except Exception as e:
            logger.error(f"모델 '{model_id}'로 쿼리 임베딩 실패: {e}")
            results[model_id] = None
    
    return results

def dispose_model(model_id: str, model_or_tuple: Union[object, tuple]):
    """
    모델 메모리 해제
    캐시에서 제거될 때 호출됨
    """
    if model_or_tuple is None:
        return

    logger.debug(f"[EMBEDDING] 모델을 해제합니다: {model_id}")
    
    model_type = _MODEL_TYPES.get(model_id, "dense")
    
    try:
        if model_type == "sparse":
            # SPLADE 모델
            tokenizer, model = model_or_tuple
            del tokenizer
            try:
                model.to("cpu")
            except Exception:
                pass
            del model
        else:
            # SentenceTransformer 모델
            try:
                model_or_tuple.to("cpu")
            except Exception:
                pass
            del model_or_tuple
    except Exception:
        pass
    
    # 모델 타입 정보 제거
    _MODEL_TYPES.pop(model_id, None)
    
    logger.debug("[EMBEDDING] 가비지 컬렉터를 호출합니다.")
    gc.collect()

    # GPU 캐시 정리
    if torch.cuda.is_available():
        try:
            torch.cuda.empty_cache()
            torch.cuda.ipc_collect()
        except Exception:
            pass
    elif hasattr(torch.backends, 'mps') and torch.backends.mps.is_available():
        try:
            torch.mps.empty_cache()
        except Exception:
            pass

def download_image(image_url: str, timeout: int = 30) -> bytes:
    """
    이미지 URL에서 이미지를 다운로드
    
    Args:
        image_url: 이미지 URL
        timeout: 다운로드 타임아웃 (초)
        
    Returns:
        이미지 바이너리 데이터
    """
    try:
        import httpx
        logger.debug(f"[IMAGE] Downloading image from: {image_url}")

        with httpx.Client(timeout=timeout, follow_redirects=True) as client:
            response = client.get(str(image_url))
            response.raise_for_status()
            
            # Content-Type 확인
            content_type = response.headers.get("content-type", "").lower()
            if not content_type.startswith("image/"):
                raise ValueError(f"URL이 이미지가 아닙니다: {content_type}")
            
            logger.debug(f"[IMAGE] Image downloaded successfully, size: {len(response.content)} bytes")
            return response.content
    except Exception as e:
        logger.error(f"[IMAGE] Failed to download image from {image_url}: {e}")
        raise

def embed_images(image_urls: List[str], model_id: str) -> List[List[float]]:
    """
    이미지 URL 리스트를 임베딩 벡터로 변환
    
    Args:
        image_urls: 이미지 URL 리스트
        model_id: HuggingFace 모델 ID (필수)
        
    Returns:
        임베딩 벡터 리스트
    """
    logger.debug(f"[IMAGE] 이미지 그룹 임베딩, 이미지 수: {len(image_urls)}, 모델: {model_id}")
    
    # 모델 로드
    model_or_tuple = get_or_load_model(model_id)
    model_type = _MODEL_TYPES.get(model_id, "dense")
    device = get_device()
    
    # SPLADE 모델은 이미지 임베딩 불가
    if model_type == "sparse":
        raise ValueError(f"모델 {model_id}는 SPLADE 모델로 이미지 임베딩을 지원하지 않습니다.")
    
    # SentenceTransformer 모델만 이미지 임베딩 지원
    model = model_or_tuple
    
    import tempfile
    import os
    import requests
    from PIL import Image
    import numpy as np
    
    temp_dir = None
    image_paths = []
    
    try:
        # 임시 디렉토리 생성
        temp_dir = tempfile.mkdtemp(prefix="embed_images_")
        logger.debug(f"[IMAGE] 임시 디렉토리 생성: {temp_dir}")
        
        # 이미지 다운로드 및 로컬에 저장
        for idx, image_url in enumerate(image_urls):
            resp = requests.get(image_url, timeout=10)
            resp.raise_for_status()
            
            # 파일 확장자 추출 (Content-Type 또는 URL에서)
            content_type = resp.headers.get("content-type", "").lower()
            if "jpeg" in content_type or "jpg" in content_type:
                ext = ".jpg"
            elif "png" in content_type:
                ext = ".png"
            elif "webp" in content_type:
                ext = ".webp"
            else:
                # URL에서 확장자 추출 시도
                ext = os.path.splitext(image_url)[1] or ".jpg"
            
            # 임시 파일 경로 생성
            image_path = os.path.join(temp_dir, f"image_{idx}{ext}")
            
            # 이미지 다운로드 및 저장
            with open(image_path, "wb") as f:
                f.write(resp.content)
            
            # RGB로 변환하여 저장 (CLIP 모델 호환성)
            image = Image.open(image_path)
            if image.mode != "RGB":
                image = image.convert("RGB")
                image.save(image_path, "JPEG")
            image_paths.append(image_path)
            logger.debug(f"[IMAGE] 이미지 저장 완료: {image_path}")
        
        # 이미지 임베딩 생성 (로컬 경로 사용)
        with torch.inference_mode():
            embeddings = model.encode(
                image_paths,  # 로컬 이미지 경로 리스트 전달
                batch_size=settings.BATCH_SIZE,
                convert_to_numpy=True,
                show_progress_bar=True,
            )
            
            # 반환값 검증
            if embeddings is None:
                raise ValueError(f"모델 {model_id}가 이미지 임베딩 결과를 반환하지 않았습니다.")
            
            # numpy array를 리스트로 변환
            if isinstance(embeddings, np.ndarray):
                result = embeddings.tolist()
            elif isinstance(embeddings, list):
                result = embeddings
            else:
                result = list(embeddings)
            
            # 빈 배열 체크
            if len(result) == 0:
                raise ValueError(f"모델 {model_id}가 빈 임베딩 결과를 반환했습니다.")
            
            logger.debug(f"[IMAGE] 임베딩 완료, 결과 크기: {len(result)} x {len(result[0]) if result else 0}")
            return result
    except Exception as e:
        logger.error(f"[IMAGE] Failed to embed images: {e}")
        raise
    finally:
        # 임시 디렉토리 정리
        if temp_dir and os.path.exists(temp_dir):
            try:
                import shutil
                shutil.rmtree(temp_dir)
                logger.debug(f"[IMAGE] 임시 디렉토리 삭제 완료: {temp_dir}")
            except Exception as e:
                logger.warning(f"[IMAGE] 임시 디렉토리 삭제 실패: {e}")

def embed_images_multi(image_urls: List[str], model_ids: List[str]) -> Dict[str, List[List[float]]]:
    """
    여러 모델로 이미지 URL 리스트를 임베딩 벡터로 변환
    
    Args:
        image_urls: 이미지 URL 리스트
        model_ids: HuggingFace 모델 ID 리스트
        
    Returns:
        모델별 임베딩 벡터 딕셔너리
    """
    results = {}
    
    for model_id in model_ids:
        try:
            embeddings = embed_images(image_urls, model_id)
            results[model_id] = embeddings
        except Exception as e:
            logger.error(f"[IMAGE] Failed to embed with model {model_id}: {e}")
            results[model_id] = None
    
    return results