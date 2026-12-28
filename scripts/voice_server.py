#!/usr/bin/env python3
"""
Śruti Local Voice Cloning & Neural TTS Sidecar Server (Apple Silicon MLX)

Runs 100% locally on Apple Silicon (M1–M4) via `mlx-audio` (Qwen3-TTS 0.6B / F5-TTS).
Exposes:
  - GET  /health           Health & active engine check (read by Śruti.app)
  - POST /v1/audio/speech  OpenAI-compatible TTS endpoint returning audio/wav

Quick setup:
  python3 -m venv ~/.local/venvs/sruti-voice
  ~/.local/venvs/sruti-voice/bin/pip install -U mlx-audio soundfile numpy
  ~/.local/venvs/sruti-voice/bin/python scripts/voice_server.py

Modes:
  1. Zero-shot Voice Cloning (default, uses ~/.config/sruti/voice_clone/ref.wav + ref.txt):
       python scripts/voice_server.py --mode clone
  2. Natural Preset Timbre (no recording needed; e.g. Vivian, Serena, Uncle_Fu, Ryan, Aiden):
       python scripts/voice_server.py --mode preset --voice Vivian
"""

from __future__ import annotations

import argparse
import io
import json
import os
import threading
import time
import wave
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any

DEFAULT_CLONE_MODEL = "mlx-community/Qwen3-TTS-12Hz-0.6B-Base-8bit"
DEFAULT_PRESET_MODEL = "mlx-community/Qwen3-TTS-12Hz-0.6B-CustomVoice-8bit"
DEFAULT_REF_DIR = Path.home() / ".config" / "sruti" / "voice_clone"

LANG_NAME_MAP = {
    "zh": "Chinese",
    "zh-tw": "Chinese",
    "zh-cn": "Chinese",
    "en": "English",
    "en-us": "English",
    "de": "German",
    "de-de": "German",
    "ja": "Japanese",
    "ko": "Korean",
}


def array_to_wav_bytes(audio_arr: Any, sample_rate: int) -> bytes:
    """Convert an MLX/NumPy float audio array [-1, 1] into 16-bit PCM WAV bytes."""
    import numpy as np

    data = np.asarray(audio_arr, dtype=np.float32).squeeze()
    if data.ndim > 1:
        data = data[0]
    data = np.clip(data, -1.0, 1.0)
    pcm16 = (data * 32767.0).astype(np.int16)
    buf = io.BytesIO()
    with wave.open(buf, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(int(sample_rate))
        wf.writeframes(pcm16.tobytes())
    return buf.getvalue()


class VoiceEngine:
    def __init__(self, mode: str, model_id: str, default_voice: str) -> None:
        self.mode = mode
        self.model_id = model_id
        self.default_voice = default_voice
        self._lock = threading.Lock()
        self._model = None
        self._last_used = 0.0
        self.idle_unload_secs = 300.0

    @property
    def label(self) -> str:
        short = self.model_id.split("/")[-1]
        if self.mode == "preset":
            return f"{short} · {self.default_voice}"
        return f"{short} · Clone"

    def unload_if_idle(self) -> None:
        """Free the model's ~2 GB of memory after a period without requests."""
        if self.idle_unload_secs <= 0 or self._model is None:
            return
        if time.time() - self._last_used < self.idle_unload_secs:
            return
        if not self._lock.acquire(blocking=False):
            return
        try:
            if self._model is None or time.time() - self._last_used < self.idle_unload_secs:
                return
            self._model = None
            import gc

            gc.collect()
            try:
                import mlx.core as mx

                mx.clear_cache()
            except Exception:
                pass
            print("[Śruti Voice] Idle: model unloaded to free memory.", flush=True)
        finally:
            self._lock.release()

    def idle_watchdog(self) -> None:
        while True:
            time.sleep(30)
            self.unload_if_idle()

    def load(self) -> None:
        if self._model is not None:
            return
        try:
            from mlx_audio.tts.utils import load_model
        except ImportError as exc:
            raise RuntimeError(
                "未安裝 mlx-audio。請先執行：\n"
                "  python3 -m venv ~/.local/venvs/sruti-voice\n"
                "  ~/.local/venvs/sruti-voice/bin/pip install -U mlx-audio soundfile numpy"
            ) from exc
        print(f"[Śruti Voice] Loading MLX model: {self.model_id} ...", flush=True)
        self._model = load_model(self.model_id)
        print(f"[Śruti Voice] Model ready ({self.label}).", flush=True)

    def warmup(self) -> None:
        """Load the model and run a tiny generation so the first real request is fast."""
        try:
            self.load()
            if self.mode == "clone" and not (DEFAULT_REF_DIR / "ref.wav").is_file():
                return
            for _ in self.synthesize_stream("你好。"):
                pass
            print("[Śruti Voice] Warm-up done.", flush=True)
        except Exception as exc:  # warm-up is best-effort
            print(f"[Śruti Voice] Warm-up skipped: {exc}", flush=True)

    def _build_kwargs(
        self,
        text: str,
        ref_audio: str | None,
        ref_text: str | None,
        voice: str | None,
        lang: str | None,
        speed: float,
    ) -> dict[str, Any]:
        if True:
            kwargs: dict[str, Any] = {"text": text}
            if speed and abs(speed - 1.0) > 0.06:
                kwargs["speed"] = float(speed)
            # Qwen3-TTS auto-detects language (lang_code="auto"); other engines may accept explicit names
            if lang and not self.model_id.lower().count("qwen3-tts"):
                mapped = LANG_NAME_MAP.get(lang.lower())
                if mapped:
                    kwargs["lang_code"] = mapped

            if self.mode == "clone":
                wav_path = Path(ref_audio).expanduser() if ref_audio else (DEFAULT_REF_DIR / "ref.wav")
                if not wav_path.is_file():
                    raise FileNotFoundError(
                        f"找不到聲音樣本 {wav_path}。請先在 Śruti 選單點「語音音色 → 錄製我的聲音樣本（8 秒）」。"
                    )
                txt = (ref_text or "").strip()
                if not txt:
                    txt_path = wav_path.with_suffix(".txt")
                    if txt_path.is_file():
                        txt = txt_path.read_text(encoding="utf-8").strip()
                kwargs["ref_audio"] = str(wav_path)
                if txt:
                    kwargs["ref_text"] = txt
            else:
                kwargs["voice"] = (voice or self.default_voice).strip()
            return kwargs

    def synthesize_stream(
        self,
        text: str,
        ref_audio: str | None = None,
        ref_text: str | None = None,
        voice: str | None = None,
        lang: str | None = None,
        speed: float = 1.0,
        interval: float = 1.0,
    ):
        """Yield raw 16-bit mono PCM chunks as soon as they are generated."""
        import numpy as np

        with self._lock:
            self._last_used = time.time()
            self.load()
            assert self._model is not None
            kwargs = self._build_kwargs(text, ref_audio, ref_text, voice, lang, speed)
            kwargs.update(stream=True, streaming_interval=float(interval))
            for r in self._model.generate(**kwargs):
                data = np.clip(np.asarray(r.audio, dtype=np.float32).squeeze(), -1.0, 1.0)
                if data.size:
                    yield (data * 32767.0).astype(np.int16).tobytes()

    def synthesize(
        self,
        text: str,
        ref_audio: str | None = None,
        ref_text: str | None = None,
        voice: str | None = None,
        lang: str | None = None,
        speed: float = 1.0,
    ) -> bytes:
        with self._lock:
            self._last_used = time.time()
            self.load()
            assert self._model is not None
            kwargs = self._build_kwargs(text, ref_audio, ref_text, voice, lang, speed)

            # Try calling generate(); drop optional kwargs unsupported by specific model architectures
            try:
                results = list(self._model.generate(**kwargs))
            except TypeError:
                kwargs.pop("lang_code", None)
                kwargs.pop("speed", None)
                results = list(self._model.generate(**kwargs))

            if not results:
                raise RuntimeError("TTS 模型未輸出音訊片段。")

            import numpy as np

            chunks = [np.asarray(r.audio, dtype=np.float32).squeeze() for r in results]
            full_audio = np.concatenate(chunks) if len(chunks) > 1 else chunks[0]
            sr = getattr(results[0], "sample_rate", None) or getattr(self._model, "sample_rate", 24000)
            return array_to_wav_bytes(full_audio, int(sr))


def make_handler(engine: VoiceEngine):
    class SrutiVoiceHandler(BaseHTTPRequestHandler):
        def log_message(self, fmt: str, *args: Any) -> None:
            print(f"[Śruti Voice] {self.address_string()} - {fmt % args}", flush=True)

        def _send_json(self, code: int, payload: dict[str, Any]) -> None:
            raw = json.dumps(payload, ensure_ascii=False).encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

        def do_GET(self) -> None:
            if self.path in ("/health", "/"):
                self._send_json(
                    200,
                    {
                        "ok": True,
                        "engine": engine.label,
                        "mode": engine.mode,
                        "model": engine.model_id,
                        "has_ref_audio": (DEFAULT_REF_DIR / "ref.wav").is_file(),
                    },
                )
            else:
                self._send_json(404, {"error": "not found"})

        def do_POST(self) -> None:
            if self.path not in ("/v1/audio/speech", "/tts", "/v1/audio/speech/stream"):
                self._send_json(404, {"error": "not found"})
                return
            try:
                length = int(self.headers.get("Content-Length", "0"))
                body = self.rfile.read(length)
                data = json.loads(body.decode("utf-8")) if body else {}
                text = str(data.get("input") or data.get("text") or "").strip()
                if not text:
                    self._send_json(400, {"error": "missing input text"})
                    return
                if self.path.endswith("/stream"):
                    self._stream_pcm(data, text)
                    return
                wav_bytes = engine.synthesize(
                    text=text,
                    ref_audio=data.get("ref_audio"),
                    ref_text=data.get("ref_text"),
                    voice=data.get("voice"),
                    lang=data.get("lang"),
                    speed=float(data.get("speed") or 1.0),
                )
                self.send_response(200)
                self.send_header("Content-Type", "audio/wav")
                self.send_header("Content-Length", str(len(wav_bytes)))
                self.end_headers()
                self.wfile.write(wav_bytes)
            except Exception as exc:
                self._send_json(500, {"error": str(exc)})

        def _stream_pcm(self, data: dict[str, Any], text: str) -> None:
            gen = engine.synthesize_stream(
                text=text,
                ref_audio=data.get("ref_audio"),
                ref_text=data.get("ref_text"),
                voice=data.get("voice"),
                lang=data.get("lang"),
                speed=float(data.get("speed") or 1.0),
                interval=float(data.get("interval") or 1.0),
            )
            try:
                first = next(gen)  # surface errors (e.g. missing ref.wav) before sending 200
            except StopIteration:
                self._send_json(500, {"error": "no audio generated"})
                return
            self.send_response(200)
            self.send_header("Content-Type", "audio/L16; rate=24000; channels=1")
            self.send_header("X-Sample-Rate", "24000")
            self.send_header("Connection", "close")
            self.end_headers()
            try:
                self.wfile.write(first)
                self.wfile.flush()
                for chunk in gen:
                    self.wfile.write(chunk)
                    self.wfile.flush()
            except (BrokenPipeError, ConnectionResetError):
                gen.close()  # client stopped playback; release the model lock
            self.close_connection = True

    return SrutiVoiceHandler


def main() -> None:
    parser = argparse.ArgumentParser(description="Śruti Local MLX Voice Cloning & Neural TTS Server")
    parser.add_argument("--mode", choices=["clone", "preset"], default="clone", help="clone (零樣本音色克隆) 或 preset (內建自然音色)")
    parser.add_argument("--model", default="", help="自訂 MLX Hugging Face 模型 ID")
    parser.add_argument("--voice", default="Vivian", help="preset 模式音色（例如 Vivian, Serena, Uncle_Fu, Ryan, Aiden）")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=int(os.environ.get("SRUTI_VOICE_PORT", "11435")))
    parser.add_argument("--preload", action="store_true", help="啟動時立即預載模型到記憶體")
    parser.add_argument("--idle-unload", type=float, default=300.0, help="閒置幾秒後卸載模型釋放記憶體（0 = 永不卸載）")
    args = parser.parse_args()

    model_id = args.model.strip() or (DEFAULT_CLONE_MODEL if args.mode == "clone" else DEFAULT_PRESET_MODEL)
    engine = VoiceEngine(mode=args.mode, model_id=model_id, default_voice=args.voice)
    engine.idle_unload_secs = float(args.idle_unload)
    threading.Thread(target=engine.idle_watchdog, daemon=True).start()
    if args.preload:
        threading.Thread(target=engine.warmup, daemon=True).start()

    server = ThreadingHTTPServer((args.host, args.port), make_handler(engine))
    print(f"[Śruti Voice] Listening on http://{args.host}:{args.port} ({engine.label})", flush=True)
    print(f"[Śruti Voice] Default ref audio: {DEFAULT_REF_DIR / 'ref.wav'}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\n[Śruti Voice] Stopped.")


if __name__ == "__main__":
    main()
