# Copyright 2026, Ryuhei Morita
# SPDX-License-Identifier: Apache-2.0
"""Reads noise_histogram's CSV: "# key=value" lines, then gate,error rows."""

import csv


def load(path):
    """Returns (meta, errors): meta maps each key to a float, errors maps
    each gate name to its outputs' errors, in the order the circuit ran
    the gates."""
    meta = {}
    rows = []
    with open(path) as f:
        for line in f:
            if line.startswith("#"):
                key, value = line[1:].strip().split("=", 1)
                meta[key] = float(value)
            else:
                rows.append(line)
    errors = {}
    for row in csv.DictReader(rows):
        errors.setdefault(row["gate"], []).append(float(row["error"]))
    return meta, errors
