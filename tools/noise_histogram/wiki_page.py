#!/usr/bin/env python3
# Copyright 2026, Ryuhei Morita
# SPDX-License-Identifier: Apache-2.0
"""Write the Noise-Histograms wiki pages (English and Japanese) from
noise_histogram's CSV.

The pages show the parameters the tool ran with, the histogram image, the
measured noise of all gate outputs against the prediction, and the
failure probability, predicted and from the measured noise. The image
and the CSV are linked at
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
    sign = "-" if mantissa < 0 else ""
    return f"{sign}{abs(mantissa):.2f}×10{str(exponent).translate(SUPERSCRIPT)}"


def stats(data):
    rms = math.sqrt(sum(e * e for e in data) / len(data))
    mean = sum(data) / len(data)
    peak = max(abs(e) for e in data)
    return rms, mean, peak


def log2_erfc(x):
    """log2 erfc(x), by erfc's asymptotic expansion where erfc underflows."""
    value = math.erfc(x)
    if value > 0:
        return math.log2(value)
    return -x * x / math.log(2) - math.log2(x * math.sqrt(math.pi))


def log2_failure(variance, margin):
    """log2 Pr[|e| >= margin] for a zero-mean Gaussian e."""
    return log2_erfc(margin / math.sqrt(2 * variance))


def alpha(log2_value):
    return f"2{str(round(log2_value)).translate(SUPERSCRIPT)}"


GATE_NAMES = {"and": "AND", "or": "OR", "and_not": "AND-NOT", "xor": "XOR"}


def gate_shapes(meta, gates):
    """Gate kinds grouped by what their failure probability depends on:
    [(names, coefficient squares summed, margin, predicted log2 p_fail)]."""
    shapes = {}
    for gate in gates:
        c = sum(meta[f"{gate}.{side}_coefficient_square"]
                for side in ("lhs", "rhs"))
        key = (c, meta[f"{gate}.margin"], meta[f"{gate}.predicted_log2_failure"])
        shapes.setdefault(key, []).append(GATE_NAMES.get(gate, gate))
    return [(" / ".join(names), *key) for key, names in shapes.items()]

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
        "params": "Parameters, fixed at the top of [`noise_histogram.cpp`]({tool}):",
        "failure_title": "## Failure probability",
        "failure_intro": (
            "A gate fails when the phase it bootstraps leaves its margin. "
            "\"Predicted\" uses the predicted output variance; \"from "
            "measurement\" uses the mean square error measured over all gate "
            "outputs above (mean included) in its place, with the "
            "modulus-switch term predicted as before. Both treat the phase "
            "error as Gaussian."
        ),
        "failure_header": "| Gate | Margin | Predicted log2 p_fail | From measurement |",
        "observed": (
            "Observed: {wrong} of {total} gate outputs decrypted to the wrong "
            "bit."
        ),
        "seed": "Seed",
        "predicted": "Predicted σ of a gate output: {sigma}.",
        "header": "| Gate outputs | Measured RMS | Measured mean | Max \\|error\\| |",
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
        "params": "パラメータ（[`noise_histogram.cpp`]({tool}) の冒頭に固定）：",
        "failure_title": "## 失敗確率",
        "failure_intro": (
            "ゲートは、bootstrap する位相が余裕を外れると失敗します。"
            "「予測」は予測した出力の分散から、「実測から」は上で全ゲート出力に"
            "ついて測った平均二乗誤差（平均のずれを含む）をその代わりに使って"
            "求めた値です。"
            "modulus switch の項はどちらも予測値です。どちらも位相の誤差を"
            "ガウス分布とみなしています。"
        ),
        "failure_header": "| ゲート | 余裕 | 予測の log2 p_fail | 実測から |",
        "observed": (
            "実際の結果：{total} 個のゲート出力のうち、誤った bit に復号された"
            "ものは {wrong} 個。"
        ),
        "seed": "seed",
        "predicted": "ゲート出力の予測 σ：{sigma}。",
        "header": "| ゲート出力の数 | 実測 RMS | 実測の平均 | 最大 \\|誤差\\| |",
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
        f"- {t['seed']}: {args.seed}",
        "",
        t["params"].format(
            tool=f"{repo_url}/blob/{args.commit}/tools/noise_histogram/noise_histogram.cpp"),
        "",
        "| Torus | Lwe n | Lwe alpha | Rlwe N | Rlwe alpha | Bg | l | KeySwitch K | t |",
        "| --- | --- | --- | --- | --- | --- | --- | --- | --- |",
        f"| {int(meta['torus_bits'])} bit | {int(meta['n'])} | "
        f"{alpha(meta['lwe_alpha_log2'])} | {int(meta['N'])} | "
        f"{alpha(meta['rlwe_alpha_log2'])} | {int(meta['Bg'])} | "
        f"{int(meta['l'])} | {int(meta['K'])} | {int(meta['t'])} |",
        "",
        f"![noise histogram]({raw_url}/noise-histogram/noise.png)",
        "",
        t["predicted"].format(sigma=sci(meta["predicted_stddev"])),
        "",
        t["header"],
        "| --- | --- | --- | --- |",
    ]
    rms, mean, peak = stats(data)
    lines.append(f"| {len(data)} | {sci(rms)} | {sci(mean)} | {sci(peak)} |")
    measured_variance = rms * rms
    lines += ["", t["failure_title"], "", t["failure_intro"], "",
              t["failure_header"], "| --- | --- | --- | --- |"]
    for names, c, margin, predicted in gate_shapes(meta, errors):
        measured = log2_failure(
            c * measured_variance + meta["modswitch_variance"], margin)
        lines.append(f"| {names} | 1/{round(1 / margin)} | {predicted:.1f} | "
                     f"{measured:.1f} |")
    lines += [
        "",
        t["observed"].format(wrong=wrong, total=len(data)),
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
