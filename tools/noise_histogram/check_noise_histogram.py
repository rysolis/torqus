#!/usr/bin/env python3
# Copyright 2026, Ryuhei Morita
# SPDX-License-Identifier: Apache-2.0
"""Fail when noise_histogram's CSV contradicts the prediction.

Checks that the measured mean square error of the gate outputs does not
exceed the predicted variance (the prediction is an upper bound), and
that every gate output decrypts to the right bit (|error| < 1/8). Exits 1
on failure.

usage: check_noise_histogram.py <in.csv>
"""

import sys

from noise_csv import load


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    meta, errors = load(sys.argv[1])
    data = [e for gate_errors in errors.values() for e in gate_errors]

    mse = sum(e * e for e in data) / len(data)
    predicted = meta["predicted_stddev"] ** 2
    variance_ok = mse <= predicted
    print(f"{len(data)} gate outputs, measured mean square {mse:.3e} <= "
          f"predicted variance {predicted:.3e}: "
          f"{'ok' if variance_ok else 'FAILED'}")

    wrong = sum(1 for e in data if abs(e) >= 0.125)
    print(f"{wrong} gate outputs decrypted to the wrong bit: "
          f"{'ok' if wrong == 0 else 'FAILED'}")

    sys.exit(0 if variance_ok and wrong == 0 else 1)


if __name__ == "__main__":
    main()
