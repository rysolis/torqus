#!/usr/bin/env python3
# Copyright 2026, Ryuhei Morita
# SPDX-License-Identifier: Apache-2.0
"""Plot noise_histogram's CSV: measured error histograms with the predicted
Gaussian overlaid, and the decryption margin on the bootstrap-input stage.

usage: plot_noise_histogram.py <in.csv> [out.png]
"""

import csv
import math
import sys

import matplotlib.pyplot as plt
import numpy as np


def load(path):
    meta = {}
    samples = {"output": [], "input": []}
    with open(path) as f:
        rows = []
        for line in f:
            if line.startswith("#"):
                key, value = line[1:].strip().split("=", 1)
                meta[key] = float(value)
            else:
                rows.append(line)
    for row in csv.DictReader(rows):
        samples[row["stage"]].append(float(row["error"]))
    return meta, {k: np.array(v) for k, v in samples.items()}


def gaussian(x, sigma):
    return np.exp(-0.5 * (x / sigma) ** 2) / (sigma * math.sqrt(2 * math.pi))


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    meta, samples = load(sys.argv[1])
    margin = meta["margin"]

    fig, axes = plt.subplots(1, 2, figsize=(12, 4.5))
    panels = [
        ("output", "gate output (after KeySwitch)", meta["predicted_output_stddev"]),
        ("input", "next bootstrap input (after mod switch)", meta["predicted_input_stddev"]),
    ]
    for ax, (stage, title, sigma) in zip(axes, panels):
        data = samples[stage]
        span = max(4 * sigma, np.abs(data).max())
        if stage == "input":
            span = max(span, 1.1 * margin)
        ax.hist(data, bins=80, range=(-span, span), density=True,
                alpha=0.6, label=f"measured ({len(data)} samples)")
        x = np.linspace(-span, span, 400)
        ax.plot(x, gaussian(x, sigma), label=f"predicted σ = {sigma:.3g}")
        if stage == "input":
            for m in (-margin, margin):
                ax.axvline(m, color="red", linestyle="--")
            ax.plot([], [], color="red", linestyle="--",
                    label=f"margin ±{margin:g}")
        ax.set_title(title)
        ax.set_xlabel("error (torus)")
        ax.legend()

    fig.suptitle("log2 failure probability (predicted): "
                 f"{meta['log2_failure_probability']:.1f}")
    fig.tight_layout()
    if len(sys.argv) > 2:
        fig.savefig(sys.argv[2], dpi=150)
    else:
        plt.show()


if __name__ == "__main__":
    main()
