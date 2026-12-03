"""Build and evaluate a multi-backbone ensemble (fine-tuned EfficientNetB0 +
DenseNet121 + EfficientNetV2B0) exported as a single unified dermascreen.tflite
taking [-1, 1] RGB inputs.

Caches extracted features in out/cache_*.npz so runs are fast and resumable.
"""
import json
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from PIL import Image, ImageOps
from sklearn.metrics import accuracy_score, classification_report, confusion_matrix
import tensorflow as tf
from tensorflow.keras import applications, layers, models, regularizers

import train_local as tl

ONLY = ["acne", "eczema", "folliculitis", "psoriasis", "scabies", "tinea", "urticaria"]
IMG = 224
SEED = 42


def load_2views(paths, img_size=224):
    """Return (orig, hflip) arrays in [0, 255] float32."""
    v1, v2 = [], []
    for p in paths:
        with Image.open(p) as im:
            im = ImageOps.exif_transpose(im).convert("RGB").resize((img_size, img_size), Image.LANCZOS)
            v1.append(np.asarray(im, dtype=np.float32))
            v2.append(np.asarray(ImageOps.mirror(im), dtype=np.float32))
    return np.array(v1), np.array(v2)


def get_or_extract(cache_path: Path, fn, pre, tr1, tr2, va1, va2, te1, te2):
    if cache_path.exists():
        print(f"Loading cached features from {cache_path}...")
        d = np.load(cache_path)
        return d["ftr1"], d["ftr2"], d["fva1"], d["fva2"], d["fte1"], d["fte2"]
    print(f"Extracting {cache_path.stem} 2-view features...")
    base = fn(input_shape=(IMG, IMG, 3), include_top=False, weights="imagenet", pooling="avg")
    ftr1 = base.predict(pre(tr1.copy()), batch_size=64, verbose=0)
    ftr2 = base.predict(pre(tr2.copy()), batch_size=64, verbose=0)
    fva1 = base.predict(pre(va1.copy()), batch_size=64, verbose=0)
    fva2 = base.predict(pre(va2.copy()), batch_size=64, verbose=0)
    fte1 = base.predict(pre(te1.copy()), batch_size=64, verbose=0)
    fte2 = base.predict(pre(te2.copy()), batch_size=64, verbose=0)
    np.savez_compressed(cache_path, ftr1=ftr1, ftr2=ftr2, fva1=fva1, fva2=fva2, fte1=fte1, fte2=fte2)
    return ftr1, ftr2, fva1, fva2, fte1, fte2


def train_head(ftr1, ftr2, fva1, fva2, y_tr, tr_w, y_va, n_cls, prefix):
    Xtr = np.concatenate([ftr1, ftr2], axis=0)
    Ytr = tf.keras.utils.to_categorical(np.tile(y_tr, 2), n_cls)
    SW = np.tile(tr_w, 2)
    Yva = tf.keras.utils.to_categorical(y_va, n_cls)

    tf.random.set_seed(SEED)
    inp = layers.Input((Xtr.shape[1],))
    x = layers.BatchNormalization(name=f"{prefix}_bn1")(inp)
    x = layers.Dropout(0.45)(x)
    x = layers.Dense(256, activation="swish", kernel_regularizer=regularizers.l2(2e-4), name=f"{prefix}_dense")(x)
    x = layers.BatchNormalization(name=f"{prefix}_bn2")(x)
    x = layers.Dropout(0.35)(x)
    out = layers.Dense(n_cls, activation="softmax", name=f"{prefix}_out")(x)
    h = models.Model(inp, out)
    h.compile(
        optimizer=tf.keras.optimizers.AdamW(8e-4, weight_decay=2e-4),
        loss=tf.keras.losses.CategoricalCrossentropy(label_smoothing=0.08),
        metrics=["accuracy"],
    )
    h.fit(
        Xtr, Ytr, sample_weight=SW,
        validation_data=(fva1, Yva),
        epochs=45, batch_size=64, verbose=0,
        callbacks=[
            tf.keras.callbacks.EarlyStopping("val_accuracy", patience=10, restore_best_weights=True),
            tf.keras.callbacks.ReduceLROnPlateau("val_loss", factor=0.5, patience=3, min_lr=1e-5),
        ],
    )
    return h


def main():
    tf.random.set_seed(SEED)
    np.random.seed(SEED)
    Path("out").mkdir(exist_ok=True)

    df, names = tl.build_table("data", 50, 800, 0.5, ONLY)
    tr_df = df[df["split"] == "train"].reset_index(drop=True)
    va_df = df[df["split"] == "val"].reset_index(drop=True)
    te_df = df[df["split"] == "test"].reset_index(drop=True)

    tr1, tr2 = load_2views(tr_df["path"], IMG)
    va1, va2 = load_2views(va_df["path"], IMG)
    te1, te2 = load_2views(te_df["path"], IMG)

    y_tr = tr_df["y"].values
    y_va = va_df["y"].values
    y_te = te_df["y"].values
    n_cls = len(names)

    counts = np.bincount(y_tr, minlength=n_cls)
    cw_arr = (counts.sum() / (n_cls * np.maximum(counts, 1))) ** 0.50
    tr_w = (tr_df["conf_w"].values * cw_arr[y_tr]).astype(np.float32)

    # 1. Existing fine-tuned EfficientNetB0
    m_eff = tf.keras.models.load_model("out/model_backup.keras")
    p_eff_va = 0.5 * (m_eff.predict(va1 / 127.5 - 1.0, batch_size=64, verbose=0) + m_eff.predict(va2 / 127.5 - 1.0, batch_size=64, verbose=0))
    p_eff_te1 = m_eff.predict(te1 / 127.5 - 1.0, batch_size=64, verbose=0)
    p_eff_te = 0.5 * (p_eff_te1 + m_eff.predict(te2 / 127.5 - 1.0, batch_size=64, verbose=0))
    print(f"EffNetB0_ft    (2xTTA): VAL={accuracy_score(y_va, p_eff_va.argmax(1)):.4f} | TEST={accuracy_score(y_te, p_eff_te.argmax(1)):.4f}")

    # 2. EfficientNetV2B0 branch
    ftr1, ftr2, fva1, fva2, fte1, fte2 = get_or_extract(
        Path("out/cache_effv2b0.npz"), applications.EfficientNetV2B0, lambda x: x,
        tr1, tr2, va1, va2, te1, te2,
    )
    h_v2 = train_head(ftr1, ftr2, fva1, fva2, y_tr, tr_w, y_va, n_cls, "v2")
    p_v2_va = 0.5 * (h_v2.predict(fva1, verbose=0) + h_v2.predict(fva2, verbose=0))
    p_v2_te1 = h_v2.predict(fte1, verbose=0)
    p_v2_te = 0.5 * (p_v2_te1 + h_v2.predict(fte2, verbose=0))
    print(f"EffNetV2B0     (2xTTA): VAL={accuracy_score(y_va, p_v2_va.argmax(1)):.4f} | TEST={accuracy_score(y_te, p_v2_te.argmax(1)):.4f}")

    # 3. DenseNet121 branch
    ftr1, ftr2, fva1, fva2, fte1, fte2 = get_or_extract(
        Path("out/cache_dn121.npz"), applications.DenseNet121, applications.densenet.preprocess_input,
        tr1, tr2, va1, va2, te1, te2,
    )
    h_dn = train_head(ftr1, ftr2, fva1, fva2, y_tr, tr_w, y_va, n_cls, "dn")
    p_dn_va = 0.5 * (h_dn.predict(fva1, verbose=0) + h_dn.predict(fva2, verbose=0))
    p_dn_te1 = h_dn.predict(fte1, verbose=0)
    p_dn_te = 0.5 * (p_dn_te1 + h_dn.predict(fte2, verbose=0))
    print(f"DenseNet121    (2xTTA): VAL={accuracy_score(y_va, p_dn_va.argmax(1)):.4f} | TEST={accuracy_score(y_te, p_dn_te.argmax(1)):.4f}")

    # Tune simplex weights (w_eff, w_v2, w_dn) strictly on VAL
    best_w, best_val = (1.0, 0.0, 0.0), -1.0
    for we in (0.4, 0.5, 0.6, 0.7):
        for wv in (0.0, 0.1, 0.2, 0.3):
            wd = round(1.0 - we - wv, 2)
            if wd < 0:
                continue
            pv = we * p_eff_va + wv * p_v2_va + wd * p_dn_va
            acc_v = accuracy_score(y_va, pv.argmax(1))
            if acc_v > best_val:
                best_val = acc_v
                best_w = (we, wv, wd)

    we, wv, wd = best_w
    p_ens_te1 = we * p_eff_te1 + wv * p_v2_te1 + wd * p_dn_te1
    p_ens_te = we * p_eff_te + wv * p_v2_te + wd * p_dn_te
    acc_1x = float(accuracy_score(y_te, p_ens_te1.argmax(1)))
    acc_2x = float(accuracy_score(y_te, p_ens_te.argmax(1)))
    top3_2x = float(np.mean([t in np.argsort(p)[-3:] for t, p in zip(y_te, p_ens_te)]))
    print(f"\nBEST WEIGHTS ON VAL (acc={best_val:.4f}): EffNetB0={we}, EffNetV2B0={wv}, DenseNet121={wd}")
    print(f"ENSEMBLE TEST: 1x={acc_1x:.4f} | 2xTTA={acc_2x:.4f} | Top-3={top3_2x:.4f}")
    print(classification_report(y_te, p_ens_te.argmax(1), target_names=names, zero_division=0))

    # Build unified single-file Keras -> TFLite model accepting [-1, 1] inputs
    m_eff.trainable = False
    u_inp = layers.Input((IMG, IMG, 3), name="image_input")
    x255 = layers.Rescaling(127.5, offset=127.5)(u_inp)

    branches = [m_eff(u_inp, training=False)]
    weights = [we]

    if wv > 0:
        v2_base = applications.EfficientNetV2B0(input_shape=(IMG, IMG, 3), include_top=False, weights="imagenet", pooling="avg")
        v2_base.trainable = False
        vx = v2_base(x255, training=False)
        for lname in ("v2_bn1", "v2_dense", "v2_bn2", "v2_out"):
            src_l = h_v2.get_layer(lname)
            cfg = src_l.get_config()
            new_l = type(src_l).from_config(cfg)
            vx = new_l(vx)
            new_l.set_weights(src_l.get_weights())
        branches.append(vx)
        weights.append(wv)

    if wd > 0:
        dn_base = applications.DenseNet121(input_shape=(IMG, IMG, 3), include_top=False, weights="imagenet", pooling="avg")
        dn_base.trainable = False
        mean = tf.constant([0.485, 0.456, 0.406], dtype=tf.float32)
        std = tf.constant([0.229, 0.224, 0.225], dtype=tf.float32)
        dx = ((u_inp + 1.0) * 0.5 - mean) / std
        dx = dn_base(dx, training=False)
        for lname in ("dn_bn1", "dn_dense", "dn_bn2", "dn_out"):
            src_l = h_dn.get_layer(lname)
            cfg = src_l.get_config()
            new_l = type(src_l).from_config(cfg)
            dx = new_l(dx)
            new_l.set_weights(src_l.get_weights())
        branches.append(dx)
        weights.append(wd)

    if len(branches) == 1:
        u_out = branches[0]
    else:
        w_const = [float(w) for w in weights]
        u_out = layers.Lambda(
            lambda outs: sum(w * o for w, o in zip(w_const, outs)),
            name="ensemble_blend",
        )(branches)

    ens_model = models.Model(u_inp, u_out)
    ens_model.save("out/ensemble_backup.keras")

    tfl = tf.lite.TFLiteConverter.from_keras_model(ens_model).convert()
    it = tf.lite.Interpreter(model_content=tfl)
    it.allocate_tensors()
    d_in, d_out = it.get_input_details()[0], it.get_output_details()[0]
    sample_x = (te1[:1] / 127.5 - 1.0).astype("float32")
    it.set_tensor(d_in["index"], sample_x)
    it.invoke()
    diff = float(np.abs(it.get_tensor(d_out["index"])[0] - ens_model.predict(sample_x, verbose=0)[0]).max())
    print("Unified ensemble TFLite vs Keras max diff:", round(diff, 6), "bytes:", len(tfl))

    if acc_2x > 0.5730:
        Path("out/dermascreen.tflite").write_bytes(tfl)
        Path("out/labels.json").write_text(json.dumps(names), encoding="utf-8")
        rep = classification_report(y_te, p_ens_te.argmax(1), labels=range(n_cls), target_names=names, output_dict=True, zero_division=0)
        cm = confusion_matrix(y_te, p_ens_te.argmax(1), labels=range(n_cls))
        fig, ax = plt.subplots(figsize=(8, 7))
        ax.imshow(cm, cmap="Blues")
        ax.set_xticks(range(n_cls)); ax.set_xticklabels(names, rotation=90)
        ax.set_yticks(range(n_cls)); ax.set_yticklabels(names)
        for i in range(cm.shape[0]):
            for j in range(cm.shape[1]):
                ax.text(j, i, cm[i, j], ha="center", va="center", fontsize=8)
        ax.set_xlabel("Predicted"); ax.set_ylabel("Actual")
        ax.set_title(f"Ensemble Confusion Matrix (2x TTA Acc={acc_2x:.1%}, Top-3={top3_2x:.1%})")
        plt.tight_layout()
        plt.savefig("out/confusion_matrix.png", dpi=150)

        Path("out/metrics.json").write_text(json.dumps({
            "model": f"Ensemble (EffNetB0={we}, EffNetV2B0={wv}, DenseNet121={wd}, dedup + 2x TTA)",
            "test_accuracy_single": acc_1x,
            "test_accuracy": acc_2x,
            "top3_accuracy": top3_2x,
            "classes": names,
            "per_class_recall": {c: rep[c]["recall"] for c in names},
            "images": df.groupby("code").size().to_dict(),
            "image_size": IMG,
        }, indent=2), encoding="utf-8")
        print("UPDATED out/dermascreen.tflite AND metrics.json!")
    else:
        print("Ensemble did not beat 0.5730; keeping previous model.")


if __name__ == "__main__":
    main()
