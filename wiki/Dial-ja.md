# Dial（日本語版）

[English](Dial)

torqus では、平文を**ダイヤル**越しに見ます。`Dial<Resolution>`（[`tfhe/cipher/dial.hpp`](https://github.com/rysolis/torqus/blob/main/include/tfhe/cipher/dial.hpp)）は Torus の値を 1 つ持ち、その値がどの目盛りにあるかを読みます。

## たとえ

`Dial<Resolution>` は、円（Torus、[0, 1)）の上に等間隔に並んだ `Resolution` 個の目盛りを持ちます。i 番目の目盛りは i / Resolution の位置にあります。

- **平文**：目盛りの位置で作った Dial です。4 つのうち 1 番目なら `Dial<4>(1)` です。
- **暗号文**：その目盛りの Torus の値を暗号化したものです。暗号化でノイズが加わるので、値は目盛りから少しずれます。
- **復号**：ノイズを含んだ Torus の値が戻ります。それから作った Dial は最も近い目盛りだけを持ち、`index()` でそれを読みます。
- **margin**：隣り合う目盛りの間隔の半分です（`Dial<R>::margin<Torus>()`）。値のずれがこれより小さければ、元の目盛りとして読めます。
- **bootstrap**：ずれた値を、新しいノイズで目盛りの上に戻します。
- **Reslot**：値を、目盛りの数が違うダイヤルに移します。例えば `Dial<2>` から `Dial<4>` へ移します。

ゲート（`HomAnd`、`HomOr`、`HomAndNot`、`HomXor`）は、入力を `Dial<4>` 越しに見て、目盛り 0 と 1（false と true）だけを使います。2 つの入力を足して 1 つの決まった点と比べるので、それぞれの入力が円の半分に収まっている必要があり、目盛り 2 と 3 は使いません。

```cpp
const Dial<4> one(true);
Ciphertext bit = encryptor.encrypt(one);
bit = HomAnd<Lwe, Rlwe, Decomp>::exec(bit, other, eval_key);
uint32_t tick = Dial<4>(decryptor.decrypt(bit)).index();
```

## ノイズを秘密にしておく

`Decryptor::decrypt` が返す値には、暗号文のノイズがまだ残っています。ある暗号文のノイズと平文が分かると、秘密鍵についての正確な一次方程式が 1 本得られ、およそ n 本集まれば秘密鍵が求まります。そのため、次の 2 点を守ります。

- 復号した値は秘密鍵の持ち主の手元に置き、外に出すのは Dial で読んだ目盛りだけにします。復号した値から作った Dial は最も近い目盛りしか持たないので、`Dial::value()` がノイズを返すことはありません。
- 復号した値は、暗号化したときの Dial（Reslot で移したなら、移した先の Dial）で読みます。目盛りの多い Dial で読むと、ノイズが目盛りのあいだに振り分けられ、`index()` からノイズの上位のビットが分かってしまいます。例えば `Dial<4>` の値を `Dial<1048576>` で読むと、ノイズのおよそ 18 ビット分が分かります。

## 誰が暗号化と復号をできるか

| 持っているもの | `Dial` を暗号化する | 復号する |
| --- | --- | --- |
| `PublicKey`（公開鍵） | `Encryptor` を通してできる | できない |
| `EvalKey`（評価鍵） | できない | できない |
| `SecretKey`（秘密鍵） | `Encryptor` を通してできる | `Decryptor` を通してできる |

ゲートは `EvalKey` で計算し、そのまま復号できる暗号文を返します。値を Dial 越しに見るのに鍵はいりません。
