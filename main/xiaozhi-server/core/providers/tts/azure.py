import os
import re
import uuid
from datetime import datetime
from xml.sax.saxutils import escape

import requests

from config.logger import setup_logging
from core.providers.tts.base import TTSProviderBase

TAG = __name__
logger = setup_logging()


class TTSProvider(TTSProviderBase):
    """Azure AI Speech (official Microsoft neural TTS) over the REST API.

    Same voices as Edge TTS (e.g. vi-VN-HoaiMyNeural) but with an SLA and low latency.
    Config: api_key (Speech resource key), region (e.g. southeastasia), voice / private_voice,
    optional rate (-100~100), volume (0~100), pitch (-100~100), output_dir.
    """

    TTS_PARAM_CONFIG = [
        ("ttsVolume", "volume", 0, 100, 50, int),
        ("ttsRate", "speech_rate", -100, 100, 0, int),
        ("ttsPitch", "pitch_rate", -100, 100, 0, int),
    ]

    def __init__(self, config, delete_audio_file):
        super().__init__(config, delete_audio_file)
        self.api_key = config.get("api_key")
        # Accept portal display names too: "East US" / "(Asia Pacific) Southeast Asia" -> "eastus" / "southeastasia"
        region = re.sub(r"\(.*?\)", "", config.get("region") or "southeastasia")
        self.region = re.sub(r"[^a-z0-9]", "", region.lower()) or "southeastasia"
        self.voice = config.get("private_voice") or config.get("voice") or "vi-VN-HoaiMyNeural"
        self.audio_file_type = "mp3"
        self.output_format = config.get("output_format") or "audio-24khz-48kbitrate-mono-mp3"

        volume = config.get("volume", "50")
        self.volume = int(volume) if volume else 50
        speech_rate = config.get("rate", "0")
        self.speech_rate = int(speech_rate) if speech_rate else 0
        pitch_rate = config.get("pitch", "0")
        self.pitch_rate = int(pitch_rate) if pitch_rate else 0
        self._apply_percentage_params(config)

        self.url = f"https://{self.region}.tts.speech.microsoft.com/cognitiveservices/v1"
        # Keep-alive session: reusing the TLS connection saves ~100-200 ms per sentence
        self.session = requests.Session()
        self.session.headers.update(
            {
                "Ocp-Apim-Subscription-Key": self.api_key or "",
                "Content-Type": "application/ssml+xml",
                "X-Microsoft-OutputFormat": self.output_format,
                "User-Agent": "xiaozhi-esp32-server",
            }
        )

    def generate_filename(self, extension=".mp3"):
        return os.path.join(
            self.output_file,
            f"tts-{datetime.now().date()}@{uuid.uuid4().hex}{extension}",
        )

    def _ssml(self, text):
        lang = "-".join(self.voice.split("-")[:2]) or "vi-VN"
        return (
            f"<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' xml:lang='{lang}'>"
            f"<voice name='{escape(self.voice)}'>"
            f"<prosody rate='{self.speech_rate:+}%' volume='{self.volume:+}%' pitch='{self.pitch_rate:+}Hz'>"
            f"{escape(text)}</prosody></voice></speak>"
        )

    async def text_to_speak(self, text, output_file):
        try:
            response = self.session.post(
                self.url, data=self._ssml(text).encode("utf-8"), timeout=(5, 15)
            )
        except Exception as e:
            raise Exception(f"Azure TTS request failed: {e}")
        if response.status_code != 200 or not response.content:
            raise Exception(
                f"Azure TTS request failed: HTTP {response.status_code} {response.text[:200]}"
            )
        if output_file:
            os.makedirs(os.path.dirname(output_file), exist_ok=True)
            with open(output_file, "wb") as f:
                f.write(response.content)
            return None
        return response.content
