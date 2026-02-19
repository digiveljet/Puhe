#!/usr/bin/env python3
"""
Long-running transcription server for Puhe.
Communicates via JSON over stdin/stdout.

Protocol:
  -> {"command": "transcribe", "audio_path": "/path/to/audio.wav"}
  <- {"status": "success", "text": "...", "audio_duration": 1.5, "processing_time": 0.8}
  -> {"command": "shutdown"}
  <- {"status": "shutdown"}
"""

import sys
import json
import time
import signal
import gc
import os
import resource

# Limit threads to reduce per-thread memory overhead
os.environ.setdefault("OMP_NUM_THREADS", "2")
os.environ.setdefault("OMP_WAIT_POLICY", "PASSIVE")

def _patch_onnxruntime():
    """Monkey-patch ONNX Runtime to disable memory arena and limit threads.
    Must be called before onnx_asr imports onnxruntime."""
    import onnxruntime as ort
    _original_init = ort.InferenceSession.__init__

    def _patched_init(self, *args, **kwargs):
        if "sess_options" not in kwargs or kwargs["sess_options"] is None:
            opts = ort.SessionOptions()
        else:
            opts = kwargs["sess_options"]
        opts.enable_cpu_mem_arena = False
        opts.enable_mem_pattern = False
        opts.intra_op_num_threads = 2
        opts.inter_op_num_threads = 1
        kwargs["sess_options"] = opts
        _original_init(self, *args, **kwargs)

    ort.InferenceSession.__init__ = _patched_init

def main():
    # Disable buffering on stdout
    sys.stdout = open(sys.stdout.fileno(), 'w', buffering=1)

    # Load model
    try:
        import soundfile as sf
        _patch_onnxruntime()
        import onnx_asr

        model = onnx_asr.load_model("nemo-parakeet-tdt-0.6b-v3", quantization="int8")

        memory_mb = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss // (1024 * 1024)
        print(json.dumps({"status": "ready", "device": "cpu", "memory_mb": memory_mb}), flush=True)

    except Exception as e:
        print(json.dumps({"status": "error", "error": str(e)}), flush=True)
        sys.exit(1)

    # Handle SIGTERM gracefully
    def handle_sigterm(signum, frame):
        print(json.dumps({"status": "shutdown"}), flush=True)
        sys.exit(0)

    signal.signal(signal.SIGTERM, handle_sigterm)

    # Main loop: read commands from stdin
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue

        try:
            request = json.loads(line)
        except json.JSONDecodeError as e:
            print(json.dumps({"status": "error", "error": f"Invalid JSON: {e}"}), flush=True)
            continue

        command = request.get("command")

        if command == "shutdown":
            print(json.dumps({"status": "shutdown"}), flush=True)
            break

        elif command == "transcribe":
            audio_path = request.get("audio_path")
            if not audio_path:
                print(json.dumps({"status": "error", "error": "Missing audio_path"}), flush=True)
                continue

            try:
                start_time = time.time()

                result = model.recognize(audio_path)
                text = result if isinstance(result, str) else str(result)
                processing_time = time.time() - start_time

                # Get audio duration, then immediately free the info object
                audio_duration = sf.info(audio_path).duration

                # Explicitly free the result object (may hold numpy arrays / ONNX tensors)
                del result

                # Force garbage collection to release intermediate buffers
                gc.collect()

                memory_mb = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss // (1024 * 1024)

                print(json.dumps({
                    "status": "success",
                    "text": text,
                    "audio_duration": round(audio_duration, 2),
                    "processing_time": round(processing_time, 2),
                    "memory_mb": memory_mb
                }), flush=True)

            except Exception as e:
                print(json.dumps({
                    "status": "error",
                    "error": str(e)
                }), flush=True)

        else:
            print(json.dumps({
                "status": "error",
                "error": f"Unknown command: {command}"
            }), flush=True)


if __name__ == "__main__":
    main()
