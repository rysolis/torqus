#!/usr/bin/env python3
# Copyright 2026, Ryuhei Morita
# SPDX-License-Identifier: Apache-2.0
"""Write the Noise-Histograms wiki pages (English and Japanese) from
noise_histogram's CSV.

The pages show the histogram image and a table of the measured noise per
gate kind against the prediction. The image and the CSV are linked at
noise-histogram/noise.{png,csv} in the wiki repository, where the caller
is expected to copy them.

usage: wiki_page.py --repo <owner/name> --commit <sha> --seed <seed>
                    --out <dir> <in.csv>
"""

import argparse
import math
from pathlib import Path

from noise_csv import load

SUPERSCRIPT = str.maketrans("-0123456789", "⁻⁰¹²³⁴⁵⁶⁷⁸⁹")


def sci(x):
    """3 significant digits as a×10ⁿ, e.g. 8.49×10⁻³."""
    if x == 0:
        return "0"
    exponent = math.floor(math.log10(abs(x)))
    mantissa = x / 10**exponent
    if round(abs(mantissa), 2) >= 10:
        mantissa /= 10
        exponent += 1
    sign = "−" if mantissa < 0 else ""
    return f"{sign}{abs(mantissa):.2f}×10{str(exponent).translate(SUPERSCRIPT)}"


def stats(data):
    rms = math.sqrt(sum(e * e for e in data) / len(data))
    mean = sum(data) / len(data)
    peak = max(abs(e) for e in data)
    return rms, mean, peak


GATE_NAMES = {"and": "AND", "or": "OR", "and_not": "AND-NOT", "xor": "XOR"}

TEXT = {
    "en": {
        "title": "# Noise Histograms",
        "other": "[日本語版](Noise-Histograms-ja)",
        "intro": (
            "The [Noise Histogram workflow]({workflow}) generates this page "
            "each time a change that can affect the noise lands on main. How "
            "the prediction is derived and how to read the histogram is "
            "explained in [Bootstrap Noise Bounds](Bootstrap-Noise-Bounds)."
        ),
        "commit": "Commit",
        "params": (
            "Parameters: the 128-bit set fixed at the top of "
            "[`noise_histogram.cpp`]({tool})"
        ),
        "seed": "Seed",
        "predicted": "Predicted σ of a gate output: {sigma}.",
        "header": "| Gate | Outputs | Measured RMS | Measured mean | Max \\|error\\| |",
        "all": "All",
        "wrong": "Gate outputs that decrypted to the wrong bit: {wrong}.",
        "csv": "Raw data",
    },
    "ja": {
        "title": "# Noise Histograms（日本語版）",
        "other": "[English](Noise-Histograms)",
        "intro": (
            "このページは、雑音に影響しうる変更が main に入るたびに "
            "[Noise Histogram ワークフロー]({workflow})が生成しています。"
            "予測の求め方とヒストグラムの読み方は "
            "[Bootstrap Noise Bounds](Bootstrap-Noise-Bounds-ja) "
            "で説明しています。"
        ),
        "commit": "コミット",
        "params": (
            "パラメータ：[`noise_histogram.cpp`]({tool}) の冒頭に固定した "
            "128-bit のパラメータ"
        ),
        "seed": "seed",
        "predicted": "ゲート出力の予測 σ：{sigma}。",
        "header": "| ゲート | 出力の数 | 実測 RMS | 実測の平均 | 最大 \\|誤差\\| |",
        "all": "全体",
        "wrong": "誤った bit に復号されたゲート出力：{wrong} 個。",
        "csv": "生データ",
    },
}


def page(lang, args, meta, errors):
    t = TEXT[lang]
    repo_url = f"https://github.com/{args.repo}"
    raw_url = f"https://raw.githubusercontent.com/wiki/{args.repo}"
    data = [e for gate_errors in errors.values() for e in gate_errors]
    wrong = sum(1 for e in data if abs(e) >= 0.125)
    lines = [
        t["title"],
        "",
        t["other"],
        "",
        t["intro"].format(
            workflow=f"{repo_url}/actions/workflows/noise-histogram.yml"),
        "",
        f"- {t['commit']}: [`{args.commit[:7]}`]({repo_url}/commit/{args.commit})",
        "- " + t["params"].format(
            tool=f"{repo_url}/blob/{args.commit}/tools/noise_histogram/noise_histogram.cpp"),
        f"- {t['seed']}: {args.seed}",
        "",
        f"![noise histogram]({raw_url}/noise-histogram/noise.png)",
        "",
        t["predicted"].format(sigma=sci(meta["predicted_stddev"])),
        "",
        t["header"],
        "| --- | --- | --- | --- | --- |",
    ]
    rows = [(GATE_NAMES.get(g, g), e) for g, e in errors.items()]
    rows.append((f"**{t['all']}**", data))
    for name, gate_errors in rows:
        rms, mean, peak = stats(gate_errors)
        lines.append(f"| {name} | {len(gate_errors)} | {sci(rms)} | "
                     f"{sci(mean)} | {sci(peak)} |")
    lines += [
        "",
        t["wrong"].format(wrong=wrong),
        "",
        f"{t['csv']}: [noise.csv]({raw_url}/noise-histogram/noise.csv)",
    ]
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--repo", required=True)
    parser.add_argument("--commit", required=True)
    parser.add_argument("--seed", required=True)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("csv")
    args = parser.parse_args()

    meta, errors = load(args.csv)
    (args.out / "Noise-Histograms.md").write_text(page("en", args, meta, errors))
    (args.out / "Noise-Histograms-ja.md").write_text(page("ja", args, meta, errors))


if __name__ == "__main__":
    main()
