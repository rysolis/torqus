# Serialization Format

This page specifies the bytes that `torqus/serialize.hpp` produces and
accepts. There are two layers:

- **Raw format** (`serialize::write` / `read` / `to_bytes` /
  `from_bytes`): the values only, with no header. Use it to exchange
  data with other libraries.
- **Envelope** (`serialize::write_enveloped` / `read_enveloped` /
  `to_bytes_enveloped` / `from_bytes_enveloped`): the raw format with a
  header in front. The header identifies the exact
  type. It is opt-in, for torqus-to-torqus storage and exchange.

Secret keys (`SecretKey`) are in neither layer; they have their own
named functions (see [Secret keys](#secret-keys)).

## Conventions

- Every integer is little-endian, whatever the host's byte order.
- Nothing is aligned or padded.
- Every ciphertext and key type has a fixed length that depends only on
  the C++ type's template parameters, with no length prefix.
  `serialize::serialized_size<T>()` returns it.
- The one variable-length encoding is `std::vector<T>`, which starts
  with its element count (see [std::vector](#stdvector)).

## Raw format

### Scalars

| Type | Encoding | Bytes |
|---|---|---|
| `ModTorus<QBit, Word>` | `value()` as an unsigned `Word` | `sizeof(Word)` |
| `ModInt<P, Word>` | `value()` as an unsigned `Word` | `sizeof(Word)` |

When `Word` is left out, `ModTorus<QBit>` is held in `uint32_t` for
`QBit` ≤ 32 and in `uint64_t` otherwise, so `ModTorus<32>` is 4 bytes and
`ModTorus<64>` is 8. `ModInt<P>` is held in `uint32_t` when `P` fits in
it and in `uint64_t` otherwise.

`ModTorus` values are written as stored (already reduced to `QBit`
bits). On read, each raw value goes through the same constructor as
`T(raw)`, so any bits above `QBit` are masked off rather than rejected.
This keeps input written by other implementations readable.

`ModInt<P>` values are written as stored, below `P`. On read, a raw value
at or above `P` is rejected with `format_error` rather than reduced. For
`ModInt<0, Word>`, which wraps at `Word`'s own width, every raw value is
valid.

### Containers

| Type | Encoding | Bytes |
|---|---|---|
| `Vector<T, Size>` | elements `[0]` … `[Size-1]` in order | `Size × size(T)` |
| `Poly<T, Size>` | coefficients `[0]` … `[Size-1]` in order | `Size × size(T)` |

### Ciphertexts and keys

| Type | Encoding (in order) | Bytes |
|---|---|---|
| `TLWE<Torus, n>` | `a` (`Vector<Torus, n>`), then `b` (`Torus`) | `(n + 1) × size(Torus)` |
| `TRLWE<Torus, N>` | `a` (`Poly<Torus, N>`), then `b` (`Poly<Torus, N>`) | `2N × size(Torus)` |
| `TRGSW<Torus, N, l>` | rows `[0]` … `[2l-1]`, each a `TRLWE<Torus, N>` | `2l × size(TRLWE)` |
| `BootstrapKey<Torus, N, l, n>` | `[0]` … `[n-1]`, each a `TRGSW<Torus, N, l>` | `n × size(TRGSW)` |
| `KeySwitchKey<Torus, n, t, m>` | `[i][j]` for `i` in `0..m-1` (outer), `j` in `0..t-1` (inner), each a `TLWE<Torus, n>` | `m × t × size(TLWE)` |
| `PublicKey<TLWE<Torus, n>, PkSamples>` | `[0]` … `[PkSamples-1]`, each a `TLWE<Torus, n>` | `PkSamples × size(TLWE)` |

Example: a `BootstrapKey<ModTorus<32, uint32_t>, 1024, 3, 630>` is
630 × 6 × 2 × 1024 × 4 = 30,965,760 bytes.

### Prepared bootstrap keys

`bootstrap_key::prepare<PolyMul>(bk)` makes a `BootstrapKey<Torus, N, l,
n, PolyMul>`. When `PolyMul` transforms polynomials (has `forward`), its
rows hold `RowPoly`, the type `forward` returns, and the key is encoded
in the same order as above, each row's `a` and `b` through
`Serde<RowPoly>`. That `Serde` is written by whoever defines `RowPoly`;
its byte size and descriptor decide the key's. A `PolyMul` without
`forward` keeps plain rows, and its key has no encoding of its own:
store the key as generated and prepare it after loading.

### std::vector

| Type | Encoding (in order) | Bytes |
|---|---|---|
| `std::vector<T>` | the element count as a u64, then each element's encoding | `8 + count × size(T)` for fixed-length `T` |

`T` can be any serializable type, including another `std::vector`. A
`std::vector` has no `serialized_size` and can't be enveloped. On read,
the count isn't trusted for allocation: elements are appended as they
decode, so a corrupt count runs out of input and throws.

### What the raw format can and cannot detect

`from_bytes<T>` rejects input that isn't exactly one encoding of `T`:
decoding must neither run out of bytes nor leave any over. For a
fixed-length `T` it first checks that the length is exactly
`serialized_size<T>()`. This catches a mismatch in `N`, `l`, `n`, `t`,
`m`, `PkSamples` or coefficient width. Two kinds of mix-up keep the same
length, so it can't catch them:

- different `QBit` with the same `Word` (e.g. `ModTorus<16, uint32_t>`
  and `ModTorus<32, uint32_t>`);
- dimensions whose products happen to match.

The stream `read<T>` doesn't check the length at all, since more data
may legitimately follow the value. Use the envelope when a mismatch has
to be caught.

## Envelope

| Field | Size | Value |
|---|---|---|
| magic | 4 bytes | the byte sequence `T` `Q` `S` `E` (`54 51 53 45`) |
| version | u32 | `1` |
| desc_len | u32 | number of u32 values in the descriptor |
| descriptor | u32 × desc_len | the type descriptor of `T` (below) |
| body | `serialized_size<T>()` | the raw format of the value, byte for byte |

Removing the first `12 + 4 × desc_len` bytes leaves the raw format.
`serialize::enveloped_size<T>()` returns the total length, and
`from_bytes_enveloped<T>` rejects input of any other length.

`read_enveloped<T>` checks magic, version, desc_len and the descriptor
in that order against what `T` expects. It throws on the first mismatch,
before reading the body.

### Type descriptor

A descriptor is a list of u32 values: a type tag, that type's own
dimensions, then the descriptor of its element type. The list is
recursive and ends at a scalar.

| Type | Descriptor |
|---|---|
| `ModTorus<QBit, Word>` | `1, QBit, sizeof(Word)` |
| `ModInt<P, Word>` | `3, P & 0xffffffff, P >> 32, sizeof(Word)` |
| `Vector<T, Size>` | `16, Size,` descriptor of `T` |
| `Poly<T, Size>` | `17, Size,` descriptor of `T` |
| `TLWE<Torus, n>` | `32, n,` descriptor of `Torus` |
| `TRLWE<Torus, N>` | `33, N,` descriptor of `Torus` |
| `TRGSW<Torus, N, l>` | `34, N, l,` descriptor of `Torus` |
| `BootstrapKey<Torus, N, l, n>` | `48, N, l, n,` descriptor of `Torus` |
| `BootstrapKey<Torus, N, l, n, PolyMul>` (prepared) | `48, N, l, n,` descriptor of `RowPoly` |
| `KeySwitchKey<Torus, n, t, m>` | `49, n, t, m,` descriptor of `Torus` |
| `PublicKey<TLWE<Torus, n>, PkSamples>` | `50, PkSamples,` descriptor of `TLWE<Torus, n>` |

Tag `2` is retired: no type uses it, and it is never given to a new one.

A ciphertext or key descriptor names only its own dimensions and its
`Torus`. Its nested parts (the TRLWE rows inside a TRGSW, for example)
are fully determined by those, so they aren't listed separately.

Example: `TLWE<ModTorus<32, uint32_t>, 630>` has the descriptor
`32, 630, 1, 32, 4`, so its envelope starts with these bytes (hex, little-endian):

```
54 51 53 45  01 00 00 00  05 00 00 00
20 00 00 00  76 02 00 00  01 00 00 00  20 00 00 00  04 00 00 00
<2524 bytes of raw TLWE>
```

## Choosing the format in one place

`serialize::Raw` and `serialize::Enveloped`
([`format.hpp`](https://github.com/rysolis/torqus/blob/main/include/torqus/serialize/format.hpp))
are the two layers as types. Each has `write`, `read<T>`, `to_bytes`
and `from_bytes<T>`. Name the format once and call it everywhere:

```cpp
using Format = serialize::Enveloped;  // or serialize::Raw
Format::write(file, bootstrap_key);
auto bk = Format::read<decltype(bootstrap_key)>(file);
```

Changing that one alias switches every call site.

## Secret keys

`serialize::write_secret` / `read_secret<SecretKey<Params>>`
([`secret.hpp`](https://github.com/rysolis/torqus/blob/main/include/torqus/serialize/secret.hpp))
save and load a `SecretKey<Params>`:

```cpp
serialize::write_secret(os, secret_key);
auto loaded = serialize::read_secret<SecretKey<Lwe>>(is);
```

| Field | Size | Value |
|---|---|---|
| element `[i]` for `i` in `0..secret_length-1` | u32 | `0` or `1` |

`secret_length` is `SecretKey<Params>::secret_length` (`n` for an Lwe key,
`N` for an Rlwe key), and the encoding is
`serialize::serialized_secret_size<SecretKey<Params>>()` = `4 * secret_length`
bytes long.
There is no header and no encryption, as in
other FHE libraries; protecting the file at rest is up to the
application. `read_secret` rejects an element other than 0 or 1
(`format_error`) and writes straight into the secret's locked,
zeroed-on-release buffer.

These are deliberately not a `Serde` specialization, so a secret can't
be passed to `to_bytes`, the envelope or a Transport.

To encrypt the saved secret without leaving plaintext in memory, use the
`std::span` overloads with a locked buffer that is zeroed on free (for
example libsodium's `sodium_malloc`), or the stream overloads with a
`std::streambuf` that encrypts as it writes. Don't go through
`std::ostringstream`: the plaintext ends up in a `std::string` whose
freed buffers aren't zeroed.

## Transport

`torqus/transport.hpp` picks the format for a protocol hand-off by
template parameter:

| Transport | Wire bytes |
|---|---|
| `DirectTransport` | none (the C++ value is passed as is) |
| `SerializedTransport` | raw format |
| `EnvelopedTransport` | envelope |

`SerializedTransport` and `EnvelopedTransport` are
`BytesTransport<serialize::Raw>` and `BytesTransport<serialize::Enveloped>`.

## Errors

| Exception | When |
|---|---|
| `serialize::format_error` | any input that isn't exactly one encoding: `from_bytes` input of the wrong length or with missing or trailing bytes; a stream passed to `read<T>`, `read_enveloped<T>` or `read_secret` that ends before the value is complete; `from_bytes_enveloped` length mismatch; envelope with a bad magic, an unsupported version or a descriptor mismatch; a `ModInt<P>` value at or above `P`; a secret element other than 0 or 1 |

## Changing the format

- **Raw format.** Any change breaks compatibility with data and
  implementations outside torqus. A new type gets a new encoding;
  existing encodings don't change.
- **Tags.** The values in the descriptor table are fixed. A new
  serializable type gets an unused tag (`TypeTag` in
  [`descriptor.hpp`](https://github.com/rysolis/torqus/blob/main/include/torqus/serialize/descriptor.hpp)),
  and a tag is never renumbered or reused. The `static_assert`s in
  [`serialize_test.cpp`](https://github.com/rysolis/torqus/blob/main/test/runtime/tfhe/serialize/serialize_test.cpp)
  pin a sample of descriptors, and
  [`wire_format_test.cpp`](https://github.com/rysolis/torqus/blob/main/test/runtime/tfhe/serialize/wire_format_test.cpp)
  pins the bytes of the scalar, ciphertext and key encodings and of the
  envelope header.
- **Envelope version.** Bump it only when the envelope header itself
  changes. A new tag doesn't need a bump: an older reader already
  rejects a descriptor it doesn't expect.

### Compatibility across versions

From v1.0.0, neither format changes within a major version: what any
v1.x writes, every later v1.x reads, raw or enveloped.

- A minor release may add a serializable type with a new encoding and a
  new tag. An older release rejects its envelope with `format_error`.
- Changing an existing encoding, a tag or the envelope header needs a new
  major version of torqus.
- The envelope version counts changes to the envelope header only, apart
  from torqus's version: a new major version of torqus that leaves the
  header alone keeps envelope version `1`.
