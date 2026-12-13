# Bootstrap Noise Bounds（日本語版）

[English](Bootstrap-Noise-Bounds)

このページでは、torqus が bootstrap 付きゲート回路の雑音をどう予測し、その予測から復号失敗確率をどう求めるか、そして予測が実測とどう比べられるかを説明します。要約は [README](https://github.com/rysolis/torqus#bootstrap-noise-bounds) にあります。

式はすべて Chillotti et al., "TFHE: Fast Fully Homomorphic Encryption over the Torus"（[eprint 2018/421](https://eprint.iacr.org/2018/421)）の平均ケースの結果を k=1 に特化したものです。以下の数値は 128-bit のパラメータを使っています。

| Lwe n | Lwe alpha | Rlwe N | Rlwe alpha | Bg | l | KeySwitch K | t |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 630 | 2⁻¹⁵ | 1024 | 2⁻²⁵ | 16 | 7 | 2 | 11 |

## ゲートはどこで失敗するか

`HomAnd` などのゲートは、2 つの Lwe 入力を足し（定数も足し）、`GateBootstrap` を実行します。`GateBootstrap` は最初にその和の各係数を 1/(2N) の倍数に丸め（modulus switch）、その位相で blind rotate します。この位相が理想値からゲートの**余裕（margin）**以内にあれば、ゲートは正しく復号されます。したがって効いてくるのは**次の bootstrap の入力**での分散です。

```
Var_in = c1² · Var(入力1) + c2² · Var(入力2) + Var_modswitch
```

| ゲート | 線形部分 | c1², c2² | 余裕 |
| --- | --- | --- | --- |
| AND / OR / AND-NOT | c1 ± c2 ± 1/8 | 1, 1 | 1/8 |
| XOR | 2 · (c1 + c2) | 4, 4 | 1/4 |

ビットは {0, 1/4} で符号化します。`GateBootstrap` 自体の出力の雑音は、それだけでは何も決めません。次のゲートの入力に流れ込むだけです。

bootstrap は入力の雑音を捨てるので、回路の 2 段目以降では、どのゲートの入力も前段のゲートの出力（`GateBootstrap` と `KeySwitch` の後）であり、深さによらず同じ分散を持ちます。この定常状態が回路全体の失敗率を決めます（1 段目の新しい暗号文の分散は alpha² = 2⁻³⁰ で、ずっと小さいです）。

## 各段の分散

`VarianceNoisePolicy<Op>`（[`variance_noise.hpp`](https://github.com/rysolis/torqus/blob/main/include/tfhe/utility/analysis/variance_noise.hpp)）が演算ごとに 1 つの式を実装しています。`Tracking` 機能を有効にすると、`Runtime` と `Evaluator` が自動でこれを評価し、暗号文ごとに結果を記録します。

| 段 | 加わる分散 | 出典 |
| --- | --- | --- |
| GateBootstrap（= BlindRotate） | n · (2·l·N·β²·Var(BK) + (1+N)·ε²) | Thm 4.3 / 6.2, Lemma 3.16 |
| KeySwitch | N·t·(K/2)²·Var(KSK) + N·ε_KS² | Thm 4.1 |
| Z/2N への modulus switch | (n+1) · (1/(4N))² | 6.1 節 |

β = Bg/2、ε = 1/(2·Bg^l) は gadget 分解のもの、ε_KS = 1/(2·K^t) は鍵切り替えのものです。論文の記述と違う点が 2 つあります。

- **KeySwitch の基数。** 論文は 2 進で分解します。torqus は任意の基数 K を許し、[-K/2, K/2) の balanced な桁を使うので、桁の大きさの上界は K/2 です。論文の 2 進は K=2 の場合にあたります。
- **桁の分散の扱い。** 論文と同じく、各桁の分散をその大きさの上界の 2 乗（β², (K/2)²）で、各丸め誤差の分散を ε² で押さえています。これは上界です。[-B/2, B/2) の一様な桁の分散は約 B²/12、一様な丸め誤差の分散は ε²/3 です。したがって予測は安全側に大きく出ます。

128-bit のパラメータでの内訳：

| 項 | 分散 | σ |
| --- | --- | --- |
| GateBootstrap, 鍵の雑音 | 2^-20.9 | 7.2×10⁻⁴ |
| GateBootstrap, 丸め | 2^-38.7 | 1.5×10⁻⁶ |
| KeySwitch, 鍵の雑音 | 2^-16.5 | 3.2×10⁻³ |
| KeySwitch, 丸め（t=11） | 2^-14.0 | 7.8×10⁻³ |
| **ゲート出力** | **2^-13.8** | **8.5×10⁻³** |
| modulus switch | 2^-14.7 | 6.1×10⁻³ |
| **AND の入力**（2·出力 + modswitch） | 2^-12.4 | 1.35×10⁻² |
| **XOR の入力**（8·出力 + modswitch） | 2^-10.7 | 2.48×10⁻² |

鍵切り替えの丸めの項が支配的です（ゲート出力の分散の約 85%）。t を 1 増やすごとに、この項は K² 分の 1 になります。

## 分散から失敗確率へ

論文の Independence Heuristic（Assumption 3.11）のもとでは、位相の誤差は多数の独立で平均 0 の項の和であり、ガウス分布として扱います。誤差が余裕に達するとゲートは失敗します。

```
log2 p_fail = log2 erfc(margin / (σ_in · √2))
```

`log2_failure_probability(variance, margin)` がこれを計算します。erfc が double でアンダーフローする領域では、erfc の漸近展開に切り替えます。

| 関数 | 用途 |
| --- | --- |
| `steady_state_gate_log2_failure_probability<Gate, Kst>()` | パラメータだけから、回路全体の失敗率を求める。 |
| `gate_log2_failure_probability<Gate>(var1, var2)` | 与えた入力の分散から求める。 |
| `tracked_gate_log2_failure_probability<Gate>(ct1, ct2)` | トラッカーが 2 つの暗号文について記録した分散から求める。 |
| `gate_output_variance<Lwe, Rlwe, Decomp, Kst>()` | パラメータからゲート出力の分散を求める。 |
| `modswitch_variance<Lwe, Rlwe>()` | modulus switch の項。 |

128-bit のパラメータでは：

| ゲート | 余裕 | 次の bootstrap 入力での σ | log2 p_fail |
| --- | --- | --- | --- |
| AND / OR / AND-NOT | 1/8 | 1.348×10⁻² | −65.6 |
| XOR | 1/4 | 2.478×10⁻² | −77.1 |

これで足りるかどうかは、用途が許容できる失敗率次第です。パラメータを選ぶときは、その失敗率（たとえば 2⁻⁶⁴ や 2⁻¹²⁸）と比べてください。

## 実測した雑音

`noise-histogram`（`-DTORQUS_BUILD_TOOLS=ON` でビルド）は、独立なゲート出力を bootstrap で作り、2 種類の誤差を記録します。各ゲート出力の誤差と、新しく作った 2 つの出力を組み合わせて modulus switch した後の、次の bootstrap 入力の誤差です。`plot_noise_histogram.py` は両方のヒストグラムを、予測ガウス分布と余裕の線を重ねて描きます。

```sh
<build-dir>/tools/noise-histogram <and|or|and_not|xor> <samples> out.csv [seed]
python3 tools/noise_histogram/plot_noise_histogram.py out.csv [out.png]
```

1 サンプルにつき bootstrap が 2 回かかります（開発機で 1 回あたり CPU 時間約 12 秒。ツールは全コアで並列に実行します）。パラメータは `tools/noise_histogram/noise_histogram.cpp` の冒頭に固定してあります。[Noise Histogram ワークフロー](https://github.com/rysolis/torqus/actions/workflows/noise-histogram.yml)は、雑音に影響しうる変更が main に入るたびに、AND と XOR についてそれぞれ 200 サンプルでこれを実行し、CSV と PNG を artifact として残します（同じ seed なら結果は決定的なので、変わるのはコードが変わったときだけです）。余裕に達したサンプルがあるか、実測の平均二乗誤差が予測分散を超えると失敗します。

AND の独立サンプル 1000 個（ゲート出力 2000 個）、seed 0：

| 段 | 予測 σ | 実測 σ | 実測の平均 | 最大誤差 |
| --- | --- | --- | --- | --- |
| ゲート出力 | 8.5×10⁻³ | 3.6×10⁻³ | −1.32×10⁻³（標準誤差 0.08×10⁻³） | 1.5×10⁻² |
| 次の bootstrap 入力 | 1.35×10⁻² | 5.6×10⁻³ | −2.68×10⁻³ | 2.1×10⁻² |

余裕 0.125 に達したサンプルはありませんでした。ヒストグラムは単峰で、予測ガウス分布の十分内側に収まっています。実測 σ は予測の約 1/2.4 で、上で述べた安全側の桁の分散の扱いから予想されるとおりです。

### 鍵ごとのずれ

誤差の平均は 0 ではなく、鍵によって変わります。

| seed（鍵） | ゲート出力の平均 |
| --- | --- |
| 0 | −1.32×10⁻³ ± 0.08×10⁻³ |
| 1 | +0.73×10⁻³ ± 0.32×10⁻³ |
| 2 | +0.79×10⁻³ ± 0.31×10⁻³ |

[-K/2, K/2) の balanced な桁の平均は 0 ではなく −1/2 です（K=2 なら桁は {−1, 0}）。鍵切り替え鍵の誤差 e_ij は鍵を作った時点で固定されるので、Σ d_ij · e_ij の平均は −½ · Σ e_ij になり、その鍵に固有の定数として現れます。典型的な大きさは ½ · √(N·t) · γ ≈ 1.6×10⁻³ で、実測と合います。鍵をランダムとみなせば、このずれは予測分散に含まれている（E[d²] = Var(d) + E[d]²）ので、上の失敗確率が過小になることはありません。ただし、固定した 1 つの鍵で見ると、余裕を片側だけ削ります。桁の平均が 0 になる分解を使えば、このずれは消えます。

## テストが確認していること

演算ごとのテスト（`gate_bootstrap_test.cpp`、`key_switch_test.cpp`、`cmux_test.cpp` など）は、各結果を 2 つの基準で確認します。`NoisePolicy<Op>`（[`noise.hpp`](https://github.com/rysolis/torqus/blob/main/include/tfhe/utility/analysis/noise.hpp)）の最悪評価の上界と、予測分散から求めた 1 サンプル用の 99% しきい値です。このしきい値 `confidence_threshold`（[`tracker_if.hpp`](https://github.com/rysolis/torqus/blob/main/include/tfhe/utility/analysis/tracker_if.hpp)）は、サブガウスの裾の評価 P(|X| > t) ≤ 2·exp(−t²/(2σ²)) を係数の数で union bound したもので、厳密な正規性を仮定せず Assumption 3.11 から導かれます。`gaussian_amplitude_for_max_of` は対応するガウス近似を比較用に表示するだけです。これらの確認は、演算や式が壊れていないかを捉えるためのもので、パラメータが十分かどうかは判定しません。その判定には上の失敗確率を使ってください。

## 制限

- 分散の式は Independence Heuristic のもとでの上界であり、厳密な予測ではありません。
- 失敗確率は位相の誤差を厳密にガウス分布とみなして計算しています。
- 公開鍵暗号化（複数の 0 の暗号文の和）の雑音はここでは扱っていません。
- 上で述べた鍵ごとのずれは、鍵ごとにはモデル化していません。
