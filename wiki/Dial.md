# Dial

[日本語](Dial-ja)

torqus looks at a plaintext through a **dial**: a `Dial<Resolution>` ([`tfhe/cipher/dial.hpp`](https://github.com/rysolis/torqus/blob/main/include/tfhe/cipher/dial.hpp)) holds a Torus value and reads which of its ticks the value is at.

## The picture

A `Dial<Resolution>` has `Resolution` ticks evenly spaced around the circle (the Torus, [0, 1)). Tick i sits at i / Resolution.

- **Plaintext**: a Dial built at a tick, `Dial<4>(1)` for tick 1 of 4.
- **Ciphertext**: encrypts the Torus value at that tick. Encryption adds noise, so the value moves a little off the tick.
- **Decryption**: gives the noisy Torus value back. A Dial built around it keeps only the nearest tick, and `index()` reads it.
- **Margin**: half the distance between two ticks, `Dial<R>::margin<Torus>()`. A value off its tick by less than this still reads as that tick.
- **Bootstrap**: puts a value that has drifted back on its tick, with fresh noise.
- **Reslot**: moves a value onto a dial with a different number of ticks, e.g. from `Dial<2>` to `Dial<4>`.

The gates (`HomAnd`, `HomOr`, `HomAndNot`, `HomXor`) look at their inputs through a `Dial<4>` and use only ticks 0 and 1 (false and true). They add two inputs and compare the sum against one fixed point, so each input has to stay within half the circle; ticks 2 and 3 are left unused.

```cpp
const Dial<4> yes(true);
Cipher<Lwe, Rlwe> bit = runtime.encrypt(yes);
// ... gates ...
bit.materialize<Kst>(ksk);
uint32_t tick = Dial<4>(runtime.decrypt(bit.ready())).index();
```

## Keep the noise secret

The value `Runtime::decrypt` returns still carries the ciphertext's noise. Knowing the noise and the message of a ciphertext gives an exact linear equation in the secret key, and about n of them give the key away. So:

- Keep the decrypted value with the secret key's holder; share only the tick a Dial reads. A Dial built around a decrypted value keeps only the nearest tick, so `Dial::value()` never returns the noise.
- Read a decrypted value through the Dial it was encrypted on, or the one a Reslot moved it onto. A Dial with more ticks splits the noise between them, so its `index()` reveals the noise's upper bits: a `Dial<4>` value read through a `Dial<1048576>` gives away about 18 bits of the noise.

## Who can encrypt and decrypt

| Holds | Encrypt a `Dial` | Decrypt |
| --- | --- | --- |
| `PublicRuntime` (public key only) | yes | no |
| `Runtime<Lwe, ...>` (the secret key) | yes | yes, Lwe-shaped ciphertexts |

A gate's result is Rlwe-shaped; `Cipher::materialize<Kst>()` switches it back to Lwe-shaped before it is decrypted. Looking at a value through a Dial needs no key.
