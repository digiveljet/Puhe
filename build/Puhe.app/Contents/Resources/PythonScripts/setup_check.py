#!/usr/bin/env python3
"""
Quick health check for Puhe's Python environment.
Exit 0 = OK, exit 1 = error.
"""

import sys
import json

def check():
    errors = []

    # Check onnx_asr is importable
    try:
        import onnx_asr
    except ImportError as e:
        errors.append(f"onnx_asr not importable: {e}")

    # Check if model is cached
    try:
        import os
        hf_home = os.environ.get("HF_HOME", os.path.expanduser("~/.cache/huggingface"))
        # Simple check: see if the hub cache directory has content
        hub_dir = os.path.join(hf_home, "hub")
        model_cached = os.path.isdir(hub_dir) and len(os.listdir(hub_dir)) > 0
    except Exception:
        model_cached = False

    if errors:
        print(json.dumps({"status": "error", "errors": errors}))
        sys.exit(1)
    else:
        print(json.dumps({
            "status": "ok",
            "device": "cpu",
            "model_cached": model_cached
        }))
        sys.exit(0)


if __name__ == "__main__":
    check()
