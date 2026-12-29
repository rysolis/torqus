// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

// Byte-buffer (de)serialization for every ciphertext/key structure this
// library hands between roles that, in a real deployment, may live on
// separate machines -- e.g. a multi-party protocol built downstream on top
// of this library, where each party runs on its own host (see
// torqus/transport.hpp).
//
// Usage: serialize::to_bytes(value) -> std::vector<std::byte>,
// serialize::from_bytes<T>(bytes) -> T. write(Writer&/std::ostream&, ...)/
// read<T>(Reader&/std::istream&) write/read an existing destination
// instead -- a real file, with no second fully-materialized byte-buffer
// copy of a huge value (see serialize/io.hpp). The raw format has no
// header; from_bytes checks that the bytes are exactly one encoding, and
// std::vector<T> of any serializable T is serializable too
// (serialize/vector.hpp). write_enveloped/
// read_enveloped (serialize/envelope.hpp) additionally check the exact
// type; serialize::Raw/Enveloped (serialize/format.hpp) pick between
// them in one place. See serialize/serde.hpp for the extension point (Serde<T>)
// new serializable types hook into. The byte layout is specified in
// https://github.com/rysolis/torqus/wiki/Serialization-Format.

#ifndef TORQUS_SERIALIZE_HPP
#define TORQUS_SERIALIZE_HPP

#include "torqus/serialize/bootstrap_key.hpp"
#include "torqus/serialize/buffer.hpp"
#include "torqus/serialize/descriptor.hpp"
#include "torqus/serialize/envelope.hpp"
#include "torqus/serialize/error.hpp"
#include "torqus/serialize/format.hpp"
#include "torqus/serialize/io.hpp"
#include "torqus/serialize/key_switch_key.hpp"
#include "torqus/serialize/public_key.hpp"
#include "torqus/serialize/secret.hpp"
#include "torqus/serialize/serde.hpp"
#include "torqus/serialize/tlwe.hpp"
#include "torqus/serialize/trgsw.hpp"
#include "torqus/serialize/trlwe.hpp"
#include "torqus/serialize/vector.hpp"

#endif  // TORQUS_SERIALIZE_HPP
