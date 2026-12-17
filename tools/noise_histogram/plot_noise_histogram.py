#!/usr/bin/env python3
# Copyright 2026, Ryuhei Morita
# SPDX-License-Identifier: Apache-2.0
"""Plot noise_histogram's CSV: a histogram of the gate outputs' error with
the predicted Gaussian overlaid.

usage: plot_noise_histogram.py <in.csv> [out.png]
"""

import math
import sys

import matplotlib.pyplot as plt
import numpy as np

from noise_csv import load


def gaussian(x, sigma):
    return np.exp(-0.5 * (x / sigma) ** 2) / (sigma * math.sqrt(2 * math.pi))


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    meta, errors = load(sys.argv[1])
    data = np.array([e for gate_errors in errors.values() for e in gate_errors])
    sigma = meta["predicted_stddev"]

    fig, ax = plt.subplots(figsize=(7, 4.5))
    span = max(4 * sigma, np.abs(data).max())
    ax.hist(data, bins=80, range=(-span, span), density=True, alpha=0.6,
            label=f"measured ({len(data)} gate outputs)")
    x = np.linspace(-span, span, 400)
    ax.plot(x, gaussian(x, sigma), label=f"predicted σ = {sigma:.3g}")
    ax.set_title("gate output error (after KeySwitch)")
    ax.set_xlabel("error (torus)")
    ax.legend()

    fig.tight_layout()
    if len(sys.argv) > 2:
        fig.savefig(sys.argv[2], dpi=150)
    else:
        plt.show()


if __name__ == "__main__":
    main()
