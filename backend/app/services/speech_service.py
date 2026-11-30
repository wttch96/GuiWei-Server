"""在归位服务器本机转写短语音，录音不写入图片库或会话。"""
from functools import lru_cache
from importlib.util import find_spec
from io import BytesIO
from threading import BoundedSemaphore

from flask import current_app
from werkzeug.datastructures import FileStorage

from app.utils.errors import ApiError

MAX_SECONDS = 60
MAX_BYTES = 8 * 1024 * 1024
SAMPLE_RATE = 16_000
AUDIO_FORMATS = {
    "audio/mp4": "mov",
    "audio/x-m4a": "mov",
    "audio/webm": "matroska",
    "audio/ogg": "ogg",
    "audio/wav": "wav",
}
_transcription_slot = BoundedSemaphore()


def status() -> dict:
    installed = all(find_spec(module) is not None for module in ("faster_whisper", "opencc"))
    return {"installed": installed, "max_seconds": MAX_SECONDS}


@lru_cache(maxsize=1)
def _model(name: str, cache_dir: str):
    from faster_whisper import WhisperModel

    return WhisperModel(name, device="cpu", compute_type="int8", download_root=cache_dir)


@lru_cache(maxsize=1)
def _simplified_converter():
    from opencc import OpenCC

    return OpenCC("t2s")


def _decode(content: bytes, audio_format: str):
    import av
    import numpy as np

    pcm = bytearray()
    # 编码器结束时可能填充不到一帧的静音，给录满 60 秒的客户端留余量。
    byte_limit = (MAX_SECONDS * SAMPLE_RATE + SAMPLE_RATE // 4) * 2
    resampler = av.AudioResampler(format="s16", layout="mono", rate=SAMPLE_RATE)
    try:
        with av.open(BytesIO(content), format=audio_format) as source:
            if not source.streams.audio:
                raise ApiError("文件中没有音轨", 422)
            for frame in source.decode(audio=0):
                for converted in resampler.resample(frame):
                    pcm.extend(converted.to_ndarray().tobytes())
                if len(pcm) > byte_limit:
                    raise ApiError(f"单次录音最多 {MAX_SECONDS} 秒", 422)
            for converted in resampler.resample(None):
                pcm.extend(converted.to_ndarray().tobytes())
    except av.error.FFmpegError as exc:
        raise ApiError("无法读取录音，请重新录制", 422) from exc
    if len(pcm) > byte_limit:
        raise ApiError(f"单次录音最多 {MAX_SECONDS} 秒", 422)
    if not pcm:
        raise ApiError("录音为空，请重新录制", 422)
    return np.frombuffer(pcm, dtype=np.int16).astype(np.float32) / 32768.0


def transcribe(upload: FileStorage | None) -> str:
    if upload is None:
        raise ApiError("请选择要转写的录音", 422)
    audio_format = AUDIO_FORMATS.get(upload.mimetype)
    if audio_format is None:
        raise ApiError("录音格式不受支持", 415)
    content = upload.stream.read(MAX_BYTES + 1)
    if not content:
        raise ApiError("录音为空，请重新录制", 422)
    if len(content) > MAX_BYTES:
        raise ApiError("录音文件不能超过 8 MB", 413)
    if not status()["installed"]:
        raise ApiError("后端尚未启用语音转写，请安装 requirements-voice.txt", 503)
    if not _transcription_slot.acquire(blocking=False):
        raise ApiError("服务器正在转写另一段录音，请稍后重试", 429)
    try:
        audio = _decode(content, audio_format)
        cfg = current_app.config
        model = _model(cfg["WHISPER_MODEL"], cfg["WHISPER_CACHE_DIR"])
        language = cfg["WHISPER_LANGUAGE"].strip().lower()
        segments, info = model.transcribe(
            audio, language=None if language == "auto" else language, vad_filter=True,
        )
        text = "".join(segment.text for segment in segments).strip()
        if text and (language == "zh" or (language == "auto" and getattr(info, "language", None) == "zh")):
            text = _simplified_converter().convert(text)
    except ApiError:
        raise
    except Exception as exc:
        current_app.logger.exception("语音转写失败")
        raise ApiError("语音转写失败，请检查服务端模型配置后重试", 503) from exc
    finally:
        _transcription_slot.release()
    if not text:
        raise ApiError("没有识别到语音，请重新录制", 422)
    return text
