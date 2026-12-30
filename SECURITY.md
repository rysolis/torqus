# Security Policy

torqus is a from-scratch TFHE implementation that has **not** undergone an
independent third-party security audit (see [Security Status](README.md#security-status)
in the README). Treat it accordingly before relying on it for anything
security-critical, and please report suspected vulnerabilities responsibly.

## Supported Versions

Security fixes go into the next release of the latest major version, as a
patch release. Older minor and major versions, and release candidates once
their release is out, get no backports. Before v1.0.0, only the latest
[release](https://github.com/rysolis/torqus/releases) is supported.

## Side Channels

torqus has not been reviewed for timing or other side channels. Code that
handles a secret value may branch on it, index memory with it or take a time
that depends on it. This matters where secrets are handled: key generation,
encryption and decryption, normally on the client. Gate evaluation on the
server works on ciphertexts and evaluation keys only.

Known examples:

- Public-key encryption (`Encryptor<PublicKey>`) decides with a branch which
  of the public key's samples to add. Its running time may reveal that
  choice, and with it the message.
- Gaussian noise is drawn with `std::normal_distribution`, whose running time
  depends on the standard library.

## Scope

In scope:

- Implementation bugs that weaken security guarantees the code claims to
  provide -- e.g. memory-safety issues, incorrect noise/parameter handling,
  key-management flaws.

Out of scope (but still welcome as a regular GitHub issue, not a private
report):

- Cryptanalytic weaknesses in the TFHE scheme itself, as opposed to this
  implementation of it -- that requires cryptographic review beyond what
  this repository can provide.
- Missing features or behavior that is documented as a known limitation
  (e.g. lack of independent audit itself, or the side channels above).

## Reporting a Vulnerability

Please report suspected vulnerabilities privately using GitHub's
[Private Vulnerability Reporting](https://github.com/rysolis/torqus/security/advisories/new)
(Security tab → "Report a vulnerability") rather than a public issue or pull
request.

Include, if possible:

- The affected file(s)/function(s) and torqus version or commit.
- A minimal reproduction or proof of concept.
- The potential impact as you understand it.

## Response

This project is maintained on a best-effort basis without a dedicated
security team or a formal SLA. We aim to acknowledge reports within a
reasonable time and will coordinate on a disclosure timeline once a report
is triaged.
