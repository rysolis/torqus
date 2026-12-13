#!/usr/bin/env python3
# Copyright 2026, Ryuhei Morita
# SPDX-License-Identifier: Apache-2.0
"""Fail when noise_histogram's CSV contradicts the prediction.

Checks, per stage, that the measured mean square error does not exceed the
predicted variance (the prediction is an upper bound), and that no
next-bootstrap-input sample reached the margin. Exits 1 on failure.

usage: check_noise_histogram.py <in.csv>
"""

import csv
import sys


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    meta = {}
    rows = []
    with open(sys.argv[1]) as f:
        for line in f:
            if line.startswith("#"):
                key, value = line[1:].strip().split("=", 1)
                meta[key] = float(value)
            else:
                rows.append(line)
    errors = {"output": [], "input": []}
    for row in csv.DictReader(rows):
        errors[row["stage"]].append(float(row["error"]))

    ok = True
    for stage in ("output", "input"):
        data = errors[stage]
        mse = sum(e * e for e in data) / len(data)
        predicted = meta[f"predicted_{stage}_stddev"] ** 2
        passed = mse <= predicted
        ok &= passed
        print(f"{stage}: {len(data)} samples, measured mean square "
              f"{mse:.3e} <= predicted variance {predicted:.3e}: "
              f"{'ok' if passed else 'FAILED'}")

    margin = meta["margin"]
    failures = sum(1 for e in errors["input"] if abs(e) >= margin)
    print(f"input: {failures} samples reached the margin {margin:g}: "
          f"{'ok' if failures == 0 else 'FAILED'}")
    ok &= failures == 0

    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
