"""Train the DermaScreen photo model locally with deduplication, SCIN agreement
weighting, EfficientNetB0 fine-tuning, label smoothing, and 3x TTA evaluation.

Results go to out/:
    dermascreen.tflite, labels.json, metrics.json, confusion_matrix.png, model_backup.keras
"""
import argparse
import ast
import hashlib
import json
import os
import random
import re
import sys
from pathlib import Path

import numpy as np
import pandas as pd
from PIL import Image, ImageOps

SEED = 42
PATTERNS = {
    "acne": r"^acne",
    "eczema": r"^eczema|atopic dermatitis",
    "tinea": r"^tinea$|^tinea (corporis|pedis|cruris|manus|faciei)|ringworm",
    "scabies": r"scabies",
    "impetigo": r"impetigo",
    "melasma": r"melasma",
    "psoriasis": r"^psoriasis",
    "urticaria": r"urticaria|hives",
    "vitiligo": r"vitiligo",
    "folliculitis": r"folliculitis",
    "molluscum": r"molluscum",
    "warts": r"wart|verruca",
    "tinea_versicolor": r"versicolor",
}
EXCLUDE = {"acne": r"keloidalis|excori|rosacea", "tinea": r"versicolor"}
EXTS = {".jpg", ".jpeg", ".png"}
DEFAULT_CLASSES = "acne,eczema,folliculitis,psoriasis,scabies,tinea,urticaria"


def map_label(label: str):
    l = str(label).lower().strip()
    for code, pat in PATTERNS.items():
        if re.search(pat, l) and not (code in EXCLUDE and re.search(EXCLUDE[code], l)):
            return code
    return None


def scin_allowed(data_dir: str, min_w: float):
    """Map SCIN case_id -> (condition_code, agreement_weight) for clear cases."""
    cases = Path(data_dir, "scin", "scin_cases.csv")
    labels = Path(data_dir, "scin", "scin_labels.csv")
    if not (cases.exists() and labels.exists()):
        return None
    sc = pd.read_csv(cases).merge(pd.read_csv(labels), on="case_id")
    out = {}
    for cid, v in zip(sc["case_id"], sc["weighted_skin_condition_label"]):
        try:
            d = ast.literal_eval(v) if isinstance(v, str) else {}
            if not d:
                continue
            k = max(d, key=d.get)
            w = float(d[k])
            if w >= min_w:
                out[str(cid)] = (map_label(k) or "other", w)
        except Exception:
            continue
    return out


def collect(data_dir: str, scin_min_w: float = 0.5) -> pd.DataFrame:
    """Scan fitz, scin_img, and extra folders, strictly deduplicating by file MD5."""
    allowed = scin_allowed(data_dir, scin_min_w)
    seen_hashes = set()
    rows = []
    dups_skipped = 0

    for src in ("fitz", "scin_img", "extra"):
        root = Path(data_dir, src)
        if not root.is_dir():
            continue
        for cdir in sorted(p for p in root.iterdir() if p.is_dir()):
            code = cdir.name
            for f in sorted(cdir.iterdir()):
                if f.suffix.lower() not in EXTS:
                    continue
                if src == "scin_img":
                    case_id = f.stem.rsplit("_", 1)[0]
                    if allowed is not None:
                        info = allowed.get(case_id)
                        if not info or info[0] != code:
                            continue
                        conf_w = info[1]
                    else:
                        conf_w = 1.0
                    group = "sc_" + case_id
                elif src == "fitz":
                    group = "fz_" + f.stem
                    conf_w = 1.0
                else:
                    group = "ex_" + f.stem
                    conf_w = 1.0

                digest = hashlib.md5(f.read_bytes()).hexdigest()
                if digest in seen_hashes:
                    dups_skipped += 1
                    continue
                seen_hashes.add(digest)
                rows.append(
                    {"path": str(f), "code": code, "source": src, "group": group, "conf_w": conf_w}
                )
    print(f"Unique images collected: {len(rows)} (skipped {dups_skipped} exact duplicates)")
    return pd.DataFrame(rows)


def build_table(data_dir: str, min_images: int, max_per_class: int, scin_min_w: float, only=None):
    df = collect(data_dir, scin_min_w)
    if only:
        df = df[df["code"].isin(only)]
    if df.empty:
        sys.exit(f"No pictures found in {data_dir}.")

    counts = df.groupby("code").size().sort_values(ascending=False)
    print("Unique pictures per condition:\n" + counts.to_string())
    keep = [c for c, n in counts.items() if n >= min_images]
    print("\nTRAINING THESE:", keep)
    print("TOO FEW:", [c for c in counts.index if c not in keep])

    df = df[df["code"].isin(keep)]
    df = df.sample(frac=1, random_state=SEED).groupby("code").head(max_per_class).reset_index(drop=True)
    names = sorted(keep)
    if "other" in names:
        names.remove("other")
        names.append("other")
    df["y"] = df["code"].map({c: i for i, c in enumerate(names)})

    from sklearn.model_selection import StratifiedGroupKFold

    fold = np.zeros(len(df), dtype=int)
    for k, (_, te) in enumerate(
        StratifiedGroupKFold(6, shuffle=True, random_state=SEED).split(df, df["y"], df["group"])
    ):
        fold[te] = k
    df["split"] = np.where(fold == 0, "test", np.where(fold == 1, "val", "train"))
    print("\n" + df.groupby(["split", "code"]).size().unstack(0).to_string())
    return df, names


def load_views(paths, img_size: int):
    """Return 3 deterministic views (original, horizontal flip, 84% center crop) in [0, 255]."""
    v1, v2, v3 = [], [], []
    for p in paths:
        with Image.open(p) as im:
            im = ImageOps.exif_transpose(im).convert("RGB")
            w, h = im.size
            crop = im.crop((int(w * 0.08), int(h * 0.08), int(w * 0.92), int(h * 0.92))).resize(
                (img_size, img_size), Image.LANCZOS
            )
            im_full = im.resize((img_size, img_size), Image.LANCZOS)
            v1.append(np.asarray(im_full, dtype=np.float32))
            v2.append(np.asarray(ImageOps.mirror(im_full), dtype=np.float32))
            v3.append(np.asarray(crop, dtype=np.float32))
    return np.array(v1), np.array(v2), np.array(v3)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", default="data")
    ap.add_argument("--out", default="out")
    ap.add_argument("--img", type=int, default=224)
    ap.add_argument("--epochs1", type=int, default=40)
    ap.add_argument("--epochs2", type=int, default=5)
    ap.add_argument("--min-images", type=int, default=50)
    ap.add_argument("--max-per-class", type=int, default=800)
    ap.add_argument("--scin-min-w", type=float, default=0.5)
    ap.add_argument("--only", default=DEFAULT_CLASSES)
    ap.add_argument("--include-other", action="store_true")
    ap.add_argument("--finetune-layers", type=int, default=45)
    args = ap.parse_args()

    os.makedirs(args.out, exist_ok=True)
    random.seed(SEED)
    np.random.seed(SEED)

    only = None if args.only.strip().lower() == "all" else [c.strip() for c in args.only.split(",") if c.strip()]
    if args.include_other and only is not None and "other" not in only:
        only.append("other")
    df, names = build_table(args.data, args.min_images, args.max_per_class, args.scin_min_w, only)

    import tensorflow as tf
    from tensorflow.keras import layers, models, regularizers
    from tensorflow.keras.applications import EfficientNetB0

    tf.random.set_seed(SEED)
    print("GPU:", tf.config.list_physical_devices("GPU"))
    IMG, BATCH = args.img, 32

    tr_df = df[df["split"] == "train"].reset_index(drop=True)
    va_df = df[df["split"] == "val"].reset_index(drop=True)
    te_df = df[df["split"] == "test"].reset_index(drop=True)

    counts = np.bincount(tr_df["y"].values, minlength=len(names))
    cw_arr = (counts.sum() / (len(names) * np.maximum(counts, 1))) ** 0.50
    tr_weights = (tr_df["conf_w"].values * cw_arr[tr_df["y"].values]).astype(np.float32)

    # ---- Stage 1: fast multi-view feature warmup for classification head ----
    feat_base = EfficientNetB0(input_shape=(IMG, IMG, 3), include_top=False, weights="imagenet", pooling="avg")
    tr1, tr2, tr3 = load_views(tr_df["path"], IMG)
    va1, _, _ = load_views(va_df["path"], IMG)
    te1, te2, te3 = load_views(te_df["path"], IMG)

    print("Extracting Stage-1 multi-view features...")
    ftr = np.concatenate(
        [
            feat_base.predict(tr1, batch_size=64, verbose=0),
            feat_base.predict(tr2, batch_size=64, verbose=0),
            feat_base.predict(tr3, batch_size=64, verbose=0),
        ],
        axis=0,
    )
    fva = feat_base.predict(va1, batch_size=64, verbose=0)
    ytr_3x = tf.keras.utils.to_categorical(np.tile(tr_df["y"].values, 3), len(names))
    sw_3x = np.tile(tr_weights, 3)
    yva_oh = tf.keras.utils.to_categorical(va_df["y"].values, len(names))

    h_inp = layers.Input((ftr.shape[1],), name="head_in")
    hx = layers.BatchNormalization(name="head_bn1")(h_inp)
    hx = layers.Dropout(0.40, name="head_drop1")(hx)
    hx = layers.Dense(192, activation="swish", kernel_regularizer=regularizers.l2(1e-4), name="head_dense")(hx)
    hx = layers.BatchNormalization(name="head_bn2")(hx)
    hx = layers.Dropout(0.30, name="head_drop2")(hx)
    h_out = layers.Dense(len(names), activation="softmax", name="head_out")(hx)
    head = models.Model(h_inp, h_out)
    head.compile(
        optimizer=tf.keras.optimizers.AdamW(learning_rate=1e-3, weight_decay=1e-4),
        loss=tf.keras.losses.CategoricalCrossentropy(label_smoothing=0.08),
        metrics=["accuracy"],
    )
    head.fit(
        ftr,
        ytr_3x,
        sample_weight=sw_3x,
        validation_data=(fva, yva_oh),
        epochs=args.epochs1,
        batch_size=64,
        verbose=2,
        callbacks=[
            tf.keras.callbacks.EarlyStopping(monitor="val_accuracy", patience=8, restore_best_weights=True),
            tf.keras.callbacks.ReduceLROnPlateau(monitor="val_loss", factor=0.5, patience=3, min_lr=1e-5),
        ],
    )

    # ---- Build full end-to-end model taking [-1, 1] inputs (matches backend/predictor.py) ----
    base = EfficientNetB0(input_shape=(IMG, IMG, 3), include_top=False, weights="imagenet")
    inp = layers.Input((IMG, IMG, 3), name="image_input")
    x = layers.Rescaling(127.5, offset=127.5)(inp)
    x = base(x, training=False)
    x = layers.GlobalAveragePooling2D()(x)
    x = layers.BatchNormalization(name="head_bn1")(x)
    x = layers.Dropout(0.40, name="head_drop1")(x)
    x = layers.Dense(192, activation="swish", kernel_regularizer=regularizers.l2(1e-4), name="head_dense")(x)
    x = layers.BatchNormalization(name="head_bn2")(x)
    x = layers.Dropout(0.30, name="head_drop2")(x)
    out = layers.Dense(len(names), activation="softmax", name="head_out")(x)
    model = models.Model(inp, out)

    for lname in ("head_bn1", "head_dense", "head_bn2", "head_out"):
        model.get_layer(lname).set_weights(head.get_layer(lname).get_weights())

    # ---- Stage 2: gentle end-to-end fine-tuning of top backbone layers ----
    if args.epochs2 > 0:
        augment = tf.keras.Sequential(
            [
                layers.RandomFlip("horizontal_and_vertical"),
                layers.RandomRotation(0.15),
                layers.RandomZoom(0.15),
                layers.RandomTranslation(0.06, 0.06),
                layers.RandomContrast(0.08),
                layers.RandomBrightness(0.08),
            ]
        )

        def make_ds(x_arr, y_arr, sw_arr=None, train=False):
            y_oh = tf.keras.utils.to_categorical(y_arr, len(names)).astype("float32")
            if sw_arr is not None:
                ds = tf.data.Dataset.from_tensor_slices((x_arr, y_oh, sw_arr))
                if train:
                    ds = ds.shuffle(len(x_arr), seed=SEED)
                    ds = ds.map(
                        lambda img, y, w: (augment(img, training=True) / 127.5 - 1.0, y, w),
                        num_parallel_calls=tf.data.AUTOTUNE,
                    )
                else:
                    ds = ds.map(lambda img, y, w: (img / 127.5 - 1.0, y, w), num_parallel_calls=tf.data.AUTOTUNE)
            else:
                ds = tf.data.Dataset.from_tensor_slices((x_arr, y_oh))
                ds = ds.map(lambda img, y: (img / 127.5 - 1.0, y), num_parallel_calls=tf.data.AUTOTUNE)
            return ds.batch(BATCH).prefetch(tf.data.AUTOTUNE)

        train_ds = make_ds(tr1, tr_df["y"].values, tr_weights, train=True)
        val_ds = make_ds(va1, va_df["y"].values, train=False)

        base.trainable = True
        for layer in base.layers[:-args.finetune_layers]:
            layer.trainable = False
        for layer in base.layers:
            if isinstance(layer, layers.BatchNormalization):
                layer.trainable = False

        model.compile(
            optimizer=tf.keras.optimizers.AdamW(learning_rate=2.5e-5, weight_decay=1e-4),
            loss=tf.keras.losses.CategoricalCrossentropy(label_smoothing=0.08),
            metrics=["accuracy"],
        )
        print(f"Fine-tuning top {args.finetune_layers} layers for up to {args.epochs2} epochs...")
        model.fit(
            train_ds,
            validation_data=val_ds,
            epochs=args.epochs2,
            verbose=2,
            callbacks=[
                tf.keras.callbacks.EarlyStopping(monitor="val_accuracy", patience=3, restore_best_weights=True),
                tf.keras.callbacks.ReduceLROnPlateau(monitor="val_loss", factor=0.5, patience=2, min_lr=1e-6),
            ],
        )

    model.save(os.path.join(args.out, "model_backup.keras"))

    # ---- Honest 3x TTA evaluation on held-out test set ----
    from sklearn.metrics import classification_report, confusion_matrix
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    p1 = model.predict(te1 / 127.5 - 1.0, batch_size=32, verbose=0)
    p2 = model.predict(te2 / 127.5 - 1.0, batch_size=32, verbose=0)
    p3 = model.predict(te3 / 127.5 - 1.0, batch_size=32, verbose=0)
    probs_tta = (p1 + p2 + p3) / 3.0

    yt = te_df["y"].values
    yp_single = p1.argmax(1)
    yp_tta = probs_tta.argmax(1)
    acc_single = float((yt == yp_single).mean())
    acc_tta = float((yt == yp_tta).mean())
    top3_tta = float(np.mean([t in np.argsort(p)[-3:] for t, p in zip(yt, probs_tta)]))

    print(
        f"\nTest single-view accuracy: {acc_single:.4f} | "
        f"3x TTA accuracy: {acc_tta:.4f} | 3x TTA Top-3: {top3_tta:.4f} (n={len(yt)})"
    )
    rep = classification_report(yt, yp_tta, labels=range(len(names)), target_names=names, output_dict=True, zero_division=0)
    print(classification_report(yt, yp_tta, labels=range(len(names)), target_names=names, zero_division=0))

    cm = confusion_matrix(yt, yp_tta, labels=range(len(names)))
    fig, ax = plt.subplots(figsize=(8, 7))
    ax.imshow(cm, cmap="Blues")
    ax.set_xticks(range(len(names)))
    ax.set_xticklabels(names, rotation=90)
    ax.set_yticks(range(len(names)))
    ax.set_yticklabels(names)
    for i in range(cm.shape[0]):
        for j in range(cm.shape[1]):
            ax.text(j, i, cm[i, j], ha="center", va="center", fontsize=8)
    ax.set_xlabel("Predicted")
    ax.set_ylabel("Actual")
    ax.set_title(f"Confusion Matrix (3x TTA Acc={acc_tta:.1%})")
    plt.tight_layout()
    plt.savefig(os.path.join(args.out, "confusion_matrix.png"), dpi=150)

    # ---- Export full-precision TFLite & verify equivalence ----
    tfl = tf.lite.TFLiteConverter.from_keras_model(model).convert()
    it = tf.lite.Interpreter(model_content=tfl)
    it.allocate_tensors()
    d_in, d_out = it.get_input_details()[0], it.get_output_details()[0]
    sample_x = (te1[:1] / 127.5 - 1.0).astype("float32")
    it.set_tensor(d_in["index"], sample_x)
    it.invoke()
    diff = float(np.abs(it.get_tensor(d_out["index"])[0] - model.predict(sample_x, verbose=0)[0]).max())
    print("tflite vs keras max difference:", round(diff, 6))

    Path(args.out, "dermascreen.tflite").write_bytes(tfl)
    Path(args.out, "labels.json").write_text(json.dumps(names), encoding="utf-8")
    metrics = {
        "model": "EfficientNetB0 (dedup + SCIN-weighted + 3x TTA)",
        "test_accuracy_single": acc_single,
        "test_accuracy": acc_tta,
        "top3_accuracy": top3_tta,
        "classes": names,
        "per_class_recall": {c: rep[c]["recall"] for c in names},
        "images": df.groupby("code").size().to_dict(),
        "image_size": IMG,
    }
    Path(args.out, "metrics.json").write_text(json.dumps(metrics, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
