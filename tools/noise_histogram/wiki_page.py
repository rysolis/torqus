#!/usr/bin/env python3
# Copyright 2026, Ryuhei Morita
# SPDX-License-Identifier: Apache-2.0
"""Write the Noise-Histograms wiki pages (English and Japanese) from
noise_histogram's CSVs.

The pages show each gate's histogram image and a table of predicted and
measured noise. Images and CSVs are linked at
noise-histogram/noise-<gate>.{png,csv} in the wiki repository, where the
caller is expected to copy them.

usage: wiki_page.py --repo <owner/name> --commit <sha> --seed <seed>
                    --out <dir> <gate>=<in.csv> ...
"""

import argparse
import csv
import math
from pathlib import Path

SUPERSCRIPT = str.maketrans("-0123456789", "⁻⁰¹²³⁴⁵⁶⁷⁸⁹")


def load(path):
    meta = {}
    rows = []
    with open(path) as f:
        for line in f:
            if line.startswith("#"):
                key, value = line[1:].strip().split("=", 1)
                meta[key] = float(value)
            else:
                rows.append(line)
    errors = {"output": [], "input": []}
    for row in csv.DictReader(rows):
        errors[row["stage"]].append(float(row["error"]))
    return meta, errors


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


def stats(meta, errors, stage):
    data = errors[stage]
    rms = math.sqrt(sum(e * e for e in data) / len(data))
    mean = sum(data) / len(data)
    peak = max(abs(e) for e in data)
    return meta[f"predicted_{stage}_stddev"], rms, mean, peak


TEXT = {
    "en": {
        "title": "# Noise Histograms",
        "other": "[日本語版](Noise-Histograms-ja)",
        "intro": (
            "The [Noise Histogram workflow]({workflow}) generates this page "
            "each time a change that can affect the noise lands on main, so "
            "edits made here are overwritten. How the prediction is derived "
            "and how to read the histograms is explained in "
            "[Bootstrap Noise Bounds](Bootstrap-Noise-Bounds)."
        ),
        "commit": "Commit",
        "params": (
            "Parameters: the 128-bit set fixed at the top of "
            "[`noise_histogram.cpp`]({tool})"
        ),
        "seed": "Seed",
        "same_output": (
            "The gate-output rows are the same in every section: the tool "
            "makes those outputs with the same bootstraps whichever gate is "
            "measured, and bootstrapping gives every gate output the same "
            "noise. The gate decides only how two outputs are combined into "
            "the next bootstrap input."
        ),
        "header": "| Stage | Predicted σ | Measured RMS | Measured mean | Max \\|error\\| |",
        "output": "Gate output",
        "input": "Next bootstrap input",
        "samples": (
            "{samples} independent samples ({outputs} gate outputs). "
            "{failures} of them reached the margin of {margin:g}. "
            "Predicted failure probability: 2^{log2:.1f}."
        ),
        "csv": "Raw data",
    },
    "ja": {
        "title": "# Noise Histograms（日本語版）",
        "other": "[English](Noise-Histograms)",
        "intro": (
            "このページは、雑音に影響しうる変更が main に入るたびに "
            "[Noise Histogram ワークフロー]({workflow})が生成しています。"
            "ここで編集しても、次の実行で上書きされます。予測の求め方と"
            "ヒストグラムの読み方は "
            "[Bootstrap Noise Bounds](Bootstrap-Noise-Bounds-ja) "
            "で説明しています。"
        ),
        "commit": "コミット",
        "params": (
            "パラメータ：[`noise_histogram.cpp`]({tool}) の冒頭に固定した "
            "128-bit のパラメータ"
        ),
        "seed": "seed",
        "same_output": (
            "ゲート出力の行は、どの節でも同じ値です。ツールは、どのゲートを"
            "測るときも同じ bootstrap でゲート出力を作り、bootstrap の後の"
            "雑音はゲートの種類によらないためです。ゲートの種類で変わるのは、"
            "2 つの出力を次の bootstrap 入力に組み合わせる方法だけです。"
        ),
        "header": "| 段 | 予測 σ | 実測 RMS | 実測の平均 | 最大 \\|誤差\\| |",
        "output": "ゲート出力",
        "input": "次の bootstrap 入力",
        "samples": (
            "独立なサンプル {samples} 個（ゲート出力 {outputs} 個）。"
            "余裕 {margin:g} に達したサンプルは {failures} 個。"
            "予測した失敗確率は 2^{log2:.1f}。"
        ),
        "csv": "生データ",
    },
}


def page(lang, args, gates):
    t = TEXT[lang]
    repo_url = f"https://github.com/{args.repo}"
    raw_url = f"https://raw.githubusercontent.com/wiki/{args.repo}"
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
        t["same_output"],
    ]
    for gate, (meta, errors) in gates:
        inputs = errors["input"]
        failures = sum(1 for e in inputs if abs(e) >= meta["margin"])
        lines += [
            "",
            f"## {gate.upper()}",
            "",
            f"![{gate.upper()}]({raw_url}/noise-histogram/noise-{gate}.png)",
            "",
            t["header"],
            "| --- | --- | --- | --- | --- |",
        ]
        for stage in ("output", "input"):
            predicted, rms, mean, peak = stats(meta, errors, stage)
            lines.append(f"| {t[stage]} | {sci(predicted)} | {sci(rms)} | "
                         f"{sci(mean)} | {sci(peak)} |")
        lines += [
            "",
            t["samples"].format(
                samples=len(inputs), outputs=len(errors["output"]),
                failures=failures, margin=meta["margin"],
                log2=meta["log2_failure_probability"]),
            "",
            f"{t['csv']}: [noise-{gate}.csv]({raw_url}/noise-histogram/noise-{gate}.csv)",
        ]
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--repo", required=True)
    parser.add_argument("--commit", required=True)
    parser.add_argument("--seed", required=True)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("csvs", nargs="+", metavar="gate=in.csv")
    args = parser.parse_args()

    gates = []
    for item in args.csvs:
        gate, path = item.split("=", 1)
        gates.append((gate, load(path)))

    (args.out / "Noise-Histograms.md").write_text(page("en", args, gates))
    (args.out / "Noise-Histograms-ja.md").write_text(page("ja", args, gates))


if __name__ == "__main__":
    main()
