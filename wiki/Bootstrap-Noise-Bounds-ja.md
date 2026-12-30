# Bootstrap Noise Bounds（日本語版）

[English](Bootstrap-Noise-Bounds)

bootstrap 付きのゲートでできた回路について、torqus が雑音をどう予測し、そこから復号の失敗確率をどう求め、予測を実測でどう確かめているかを説明します。main の最新の実測は [Noise Histograms](Noise-Histograms-ja) にあります。

式は Chillotti et al., "TFHE: Fast Fully Homomorphic Encryption over the Torus"（[eprint 2018/421](https://eprint.iacr.org/2018/421)）の平均ケースの結果を k=1 にしたものです。数値は README のパラメータ（安全性は約 132 bit。README の「Parameters and noise」を参照）での値です。

| Lwe n | Lwe alpha | Rlwe N | Rlwe alpha | Bg | l | KeySwitch K | t |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 750 | 2⁻¹⁶ | 1024 | 2⁻²³ | 32 | 4 | 8 | 4 |

## ゲートはどこで失敗するか

ビットは 0 と 1/4 で表します。ゲートは 2 つの入力の線形結合に定数を足し、その和を 1/(2N) の倍数に丸め（modulus switch）、その位相だけ blind rotate します。位相がゲートの**余裕（margin）**以内に収まっていれば正しく復号されるので、失敗を決めるのは**次の bootstrap の入力**での分散です。

```
Var_in = c1² · Var(入力1) + c2² · Var(入力2) + Var_modswitch
```

| ゲート | 線形部分 | c1², c2² | 余裕 |
| --- | --- | --- | --- |
| AND / OR / AND-NOT | c1 ± c2 ± 1/8 | 1, 1 | 1/8 |
| XOR | 2 · (c1 + c2) | 4, 4 | 1/4 |

bootstrap は入力の雑音を捨てるので、回路の 2 段目以降では、どの入力も前のゲートの出力（`GateBootstrap` と `KeySwitch` の後）で、深さによらず同じ分散を持ちます。この定常状態が回路全体の失敗率を決めます。1 段目の新しい暗号文の分散（2⁻³²）はこれよりずっと小さいです。

## 各段の分散

`VarianceNoisePolicy<Op>`（[`variance_noise.hpp`](https://github.com/rysolis/torqus/blob/main/include/torqus/utility/analysis/variance_noise.hpp)）が演算ごとに 1 つずつ式を実装しています。`compute` は、演算の雑音を持つ入力（暗号文、`BlindRotate`・`GateBootstrap`・`KeySwitch` では鍵）の分散を受け取り、出力の分散を返します。

| 段 | 加わる分散 | 出典 |
| --- | --- | --- |
| GateBootstrap（= BlindRotate） | n · (2·l·N·β²·Var(BK) + (1+N)·ε²) | Thm 4.3 / 6.2, Lemma 3.16 |
| KeySwitch | N·t·(K/2)²·Var(KSK) + N·ε_KS² | Thm 4.1 |
| Z/2N への modulus switch | (n+1) · (1/(4N))² | 6.1 節 |

Var(BK) = (Rlwe alpha)²、Var(KSK) = (Lwe alpha)²、β = Bg/2、ε = 1/(2·Bg^l)、ε_KS = 1/(2·K^t) です。論文と違う点が 3 つあります。

- **KeySwitch の基数**：論文は 2 進で分解します。torqus は任意の基数 K で、[-K/2, K/2) の balanced な桁を使います。2 進は K=2 の場合です。
- **桁の分散**：論文と同じく、桁の分散をその大きさの上界の 2 乗（β², (K/2)²）で、丸め誤差の分散を ε² で押さえています。一様な桁の分散は実際には約 B²/12、一様な丸め誤差は ε²/3 なので、予測は上界になります。
- **狭い Torus への KeySwitch**：変換先の Torus のビット数 q が変換元より少ないとき、`mod_switch` が `b()` と各 `a()[i]` を 2^-q 刻みに丸めるので、KeySwitch の行に (N+1)·(2^-(q+1))² が加わります。ゲートは同じ幅の Torus どうしで切り替えるので、この項は 0 です。

このパラメータでの内訳：

| 項 | 分散 | σ |
| --- | --- | --- |
| GateBootstrap、鍵の雑音 | 2^-15.4 | 4.7×10⁻³ |
| GateBootstrap、丸め | 2^-22.4 | 4.2×10⁻⁴ |
| KeySwitch、鍵の雑音 | 2^-16.0 | 3.9×10⁻³ |
| KeySwitch、丸め（t=4） | 2^-16.0 | 3.9×10⁻³ |
| **ゲート出力** | **2^-14.2** | **7.3×10⁻³** |
| modulus switch | 2^-14.4 | 6.7×10⁻³ |

最も大きいのは bootstrap 鍵の雑音で、ゲート出力の分散の約 42% を占めます。鍵切り替えの鍵の雑音と丸めはそれぞれ約 29% です。桁を 1 つ増やす（l + 1 または t + 1）と、その段の丸めは Bg² または K² 分の 1 になり、鍵の雑音は桁数に比例して増えます。

## 分散から失敗確率へ

論文の Independence Heuristic（Assumption 3.11）のもとで位相の誤差をガウス分布として扱い、誤差が余裕に達するとゲートは失敗するとします。

```
log2 p_fail = log2 erfc(margin / (σ_in · √2))
```

| ゲート | 次の bootstrap 入力での σ | log2 p_fail |
| --- | --- | --- |
| AND / OR / AND-NOT | 1.228×10⁻²（2^-12.7） | -78.4 |
| XOR | 2.166×10⁻²（2^-11.1） | -100.0 |

これを、用途が許せる失敗率（たとえば 2⁻⁶⁴ や 2⁻¹²⁸）と比べてください。

| 関数 | 求めるもの |
| --- | --- |
| `steady_state_gate_log2_failure_probability<Gate, Kst>()` | パラメータから、回路全体の失敗率 |
| `gate_log2_failure_probability<Gate>(var1, var2)` | 与えた入力の分散での失敗率 |
| `gate_output_variance<Lwe, Rlwe, Decomp, Kst>()` | ゲート出力の分散 |
| `modswitch_variance<Lwe, Rlwe>()` | modulus switch の項 |
| `log2_failure_probability(variance, margin)` | 上の式。erfc がアンダーフローする範囲では漸近展開を使う |

## 実測した雑音

`noise-histogram`（`-DTORQUS_BUILD_TOOLS=ON` でビルド）は、AND、OR、AND-NOT、XOR の 4 層のゲートを実行します。各ゲートは前の層の出力を 2 つ受け取り（最初の層は新しい暗号文）、すべてのゲート出力の誤差を記録します。`plot_noise_histogram.py` はそれを 1 つのヒストグラムにし、予測したガウス分布を重ねて描きます。

```sh
<build-dir>/tools/noise-histogram <samples> out.csv [seed]
python3 tools/noise_histogram/plot_noise_histogram.py out.csv [out.png]
```

1 サンプルが bootstrap 1 回です（開発機で CPU 時間約 9 秒。ツールは全コアを使います）。パラメータは [`noise_histogram.cpp`](https://github.com/rysolis/torqus/blob/main/tools/noise_histogram/noise_histogram.cpp) の冒頭に固定してあります。[Noise Histogram ワークフロー](https://github.com/rysolis/torqus/actions/workflows/noise-histogram.yml)は、雑音に影響しうる変更が main に入ると 400 サンプルで実行し、誤った bit に復号された出力があるか、平均二乗誤差が予測した分散を超えると失敗します。

### ヒストグラムの読み方

どのゲートも同じ test vector を使うので、出力はすべて同じ分布です。棒（面積を 1 に正規化）は 1 つの山になって曲線の内側に収まり、予測が上界なので普通は曲線より狭くなります。棒が曲線より広い場合は予測が雑音を過小評価しており、失敗確率も信用できません。山が 2 つある場合や外れた値の塊がある場合は、どこかの演算が壊れています。山の中心が 0 から少しずれるのは想定どおりです（[鍵ごとのずれ](#鍵ごとのずれ)）。

失敗確率そのものは測れません。数百サンプルでは 2⁻⁶⁰ は観測できないためです。ヒストグラムで確かめるのは、そのもとになる出力の分散の予測が楽観的でないことです。[Noise Histograms](Noise-Histograms-ja) には、実測の分散から計算し直した失敗確率と、実際に誤って復号された出力の数も載せています。

### 鍵ごとのずれ

誤差の平均は鍵によって変わります（seed ごとにゲート出力 400 個、± は標準誤差 1 つ分）。

| seed（鍵） | ゲート出力の平均 |
| --- | --- |
| 0 | +0.79×10⁻³ ± 0.19×10⁻³ |
| 1 | +0.06×10⁻³ ± 0.19×10⁻³ |
| 2 | -0.01×10⁻³ ± 0.18×10⁻³ |

[-K/2, K/2) の balanced な桁の平均は -1/2 です（K=8 なら -4, …, 3）。鍵切り替え鍵の誤差 e_ij は鍵の生成時に決まるので、Σ d_ij · e_ij の平均 -½ · Σ e_ij はその鍵に固有の定数になり、典型的な大きさは ½ · √(N·t) · Lwe alpha ≈ 4.9×10⁻⁴ です。鍵をランダムとみなせばこのずれは予測した分散に含まれる（E[d²] = Var(d) + E[d]²）ので、失敗確率が過小になることはありません。ただし 1 つの鍵に固定すると、余裕を片側だけ削ります。平均が 0 の桁を使えば消えます。

## テストが確認していること

演算ごとのテスト（`gate_bootstrap_test.cpp`、`key_switch_test.cpp`、`cmux_test.cpp` など）は、各結果を `NoisePolicy<Op>`（[`noise.hpp`](https://github.com/rysolis/torqus/blob/main/include/torqus/utility/analysis/noise.hpp)）の最悪評価の上界と、予測した分散から求めた 1 サンプル用の 99% のしきい値 `confidence_threshold`（[`test/support/tracking.hpp`](https://github.com/rysolis/torqus/blob/main/test/support/tracking.hpp)）と比べます。しきい値は、サブガウスの裾の評価 P(|X| > t) ≤ 2·exp(-t²/(2σ²)) に係数の数での union bound をかけたものです。これで捉えるのは演算や式の誤りで、パラメータが弱すぎることではありません。

サンプル数 `PkSamples` の `PublicKey` で暗号化した暗号文の誤差の分散は (PkSamples / 2)·α² です（`public_key_encryption_variance`、[`variance_noise.hpp`](https://github.com/rysolis/torqus/blob/main/include/torqus/utility/analysis/variance_noise.hpp)）。`GateFailureProbabilityTest.ReportsPublicKeyInputsAtProductionParams` は、`min_public_key_samples` 個のサンプルと README のパラメータで、その暗号文 2 つを入力にしたゲートの失敗確率を約 2⁻²²⁸（AND）と 2⁻⁶⁷⁴（XOR）と求めます。
