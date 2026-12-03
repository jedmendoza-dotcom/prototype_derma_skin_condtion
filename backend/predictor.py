"""Photo model slot. If no trained model file exists, predict() returns None and the app
uses the symptom rules only. Put the trained files in backend/models/:
    models/dermascreen.tflite   models/labels.json
"""
import json
import os
from pathlib import Path

_state = {"loaded": False, "interp": None, "labels": None}


def _load():
    if _state["loaded"]:
        return
    _state["loaded"] = True
    base = Path(os.environ.get("MODEL_DIR", "models"))
    mp, lp = base / "dermascreen.tflite", base / "labels.json"
    if not (mp.exists() and lp.exists()):
        return
    try:
        try:
            from ai_edge_litert.interpreter import Interpreter        # pip install ai-edge-litert
        except ImportError:
            try:
                from tflite_runtime.interpreter import Interpreter    # Linux / Mac
            except ImportError:
                from tensorflow.lite.python.interpreter import Interpreter  # pip install tensorflow
        it = Interpreter(model_path=str(mp))
        it.allocate_tensors()
        _state["interp"] = it
        _state["labels"] = json.loads(lp.read_text(encoding="utf-8"))
    except Exception as e:                      # a broken model must not break screening
        print("Model not loaded:", e)


def available() -> bool:
    _load()
    return _state["interp"] is not None


def _run_one(it, inp, out, pil_img, w: int, h: int):
    import numpy as np

    x = np.asarray(pil_img.resize((w, h)), dtype=np.float32) / 127.5 - 1.0
    it.set_tensor(inp["index"], x[None, ...].astype(inp["dtype"]))
    it.invoke()
    return it.get_tensor(out["index"])[0]


def predict(img):
    """img: PIL RGB image. Uses 2-view Test-Time Augmentation (orig + horizontal flip)."""
    _load()
    it = _state["interp"]
    if it is None:
        return None
    import numpy as np
    from PIL import ImageOps

    inp, out = it.get_input_details()[0], it.get_output_details()[0]
    h, w = inp["shape"][1], inp["shape"][2]

    rgb = img.convert("RGB")
    views = (rgb, ImageOps.mirror(rgb))

    probs = np.mean([_run_one(it, inp, out, v, w, h) for v in views], axis=0)
    return {lab: float(v) for lab, v in zip(_state["labels"], probs)}
