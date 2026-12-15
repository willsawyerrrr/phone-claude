import asyncio
import logging
import signal
from pathlib import Path

from aiohttp import web

from voice_pipeline import telemetry
from voice_pipeline.config import Settings
from voice_pipeline.models import SileroVad, SpeakerBank, WhisperTranscriber
from voice_pipeline.server import Pipeline


async def serve(settings: Settings) -> None:
    models = Path(settings.models_dir)
    vad_path = models / "silero_vad.onnx"
    voices = SpeakerBank(models)
    pipeline = Pipeline(
        settings,
        lambda: SileroVad.load(vad_path, settings.vad_threshold),
        WhisperTranscriber(models / settings.whisper_model),
        voices.get(settings.tts_voice),
        voices=voices,
    )

    stop = asyncio.Event()
    loop = asyncio.get_running_loop()
    for sig in (signal.SIGTERM, signal.SIGINT):
        loop.add_signal_handler(sig, stop.set)

    audiosocket = await asyncio.start_server(
        pipeline.handle_audiosocket, "0.0.0.0", settings.audiosocket_port
    )
    runner = web.AppRunner(pipeline.app(), access_log=None)
    await runner.setup()
    await web.TCPSite(runner, "0.0.0.0", settings.http_port).start()
    device_runner = web.AppRunner(pipeline.device_app(), access_log=None)
    await device_runner.setup()
    await web.TCPSite(device_runner, "0.0.0.0", settings.device_port).start()
    logging.getLogger(__name__).info(
        "listening: audiosocket %d, http %d, device %d",
        settings.audiosocket_port,
        settings.http_port,
        settings.device_port,
    )

    await stop.wait()
    logging.getLogger(__name__).info("shutting down")
    audiosocket.close()
    await pipeline.shutdown()
    await runner.cleanup()
    await device_runner.cleanup()


def main() -> None:
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(name)s %(message)s")
    telemetry.configure()
    asyncio.run(serve(Settings.from_env()))
