# Changelog

All notable changes to `blood-nats` are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.6] - 2027-01-02

- Try resolved addresses in order within one five-second TCP connection timeout.
- Reject oversized publications locally with `NatsError.Protocol`. The server's `max_payload` limit includes encoded headers.

## [0.1.5] - 2027-01-02

- Renamed `decode_headers_lenient` to `decode_headers`. It still preserves valid headers and reports the first malformed line in `header_error`.

## [0.1.4] - 2027-01-02

- Keep live test host capabilities in the test-only module so Blood accepts the library as a fetched dependency.
- Recognize JetStream error 10043 (missing sequence during deletion) as `NotFound`.

## [0.1.3] - 2027-01-02

- Direct Get takes the stream name from the request, including when malformed headers absorb the first broker header.
- Failed writes retire the transport. Subscription-specific waits keep asynchronous server errors separate from replies. Use `take_async_error()` to retrieve the first pending error.
- Removed the strict `decode_headers` function. Use `decode_headers_lenient` and check `header_error`.

## [0.1.2] - 2027-01-01

### Fixed
- **Direct Get header spoofing protection:** Added `last_header()` to `Message`, `JsMessage`, and `StoredMessage`, and updated `parse_direct_get_reply` to read the final (broker-appended) `Nats-Stream`, `Nats-Sequence`, `Nats-Subject`, and `Nats-Time-Stamp` headers instead of publisher-supplied earlier values.
- **Resilient `HMSG` header decoding:** Switched `FrameDecoder`'s `HMSG` path to a byte-level lenient header decoder (`decode_headers_lenient`) that always consumes the full wire frame, preserves subsequent valid headers (including broker-appended Direct Get metadata), and surfaces malformed header lines via `header_error: Option<str>` on `Message`, `JsMessage`, and `StoredMessage` instead of wedging the connection.

### Added
- Unit tests covering `Message.last_header`, adversarial duplicate Direct Get metadata headers, and malformed `HMSG` header lines without wedging subsequent frames.

## [0.1.1] - 2027-01-01

### Fixed
- **Frame decoding bounds & overflow protection:** Guarded `MSG`/`HMSG` payload length calculations against `u64` addition overflow, capped control lines and headers at 64 KiB, and enforced server-advertised `max_payload` (capped at 64 MiB).
- **Request cleanup & subscription isolation:** Tracked active subscription IDs (`active_sids`), performed best-effort `UNSUB` on all `Client.request` failure/timeout paths, and discarded late replies for unsubscribed SIDs so they cannot be returned to unrelated `next_msg()` callers.
- **Deadline enforcement & queue caps:** Checked deadlines on every I/O loop iteration (plain, TLS, handshake, and initial `INFO`) instead of only on `WouldBlock`, used saturating `u64` deadline arithmetic, and capped buffered client receive queues at 1,024 messages / 32 MiB.
- **URL redaction, percent-decoding & auth parsing:** Hardened `redact_url` and `parse_url` against `/`, `@`, and `?` in malformed userinfo, added percent-decoding for URL userinfo credentials, and allowed bare base64 tokens with trailing `=`/`==` padding in `parse_auth`.
- **Diagnostic sanitization:** Sanitized ASCII C0/DEL, UTF-8 C1, BiDi override, and Unicode line-separator characters in `NatsError.message`.
- **JetStream & KV response validation:** Rejected malformed non-object `error` fields and verified `success: true` / `name` fields on delete and consumer-create API responses.

### Added
- Unit and live tests covering `u64::MAX` / oversized frame rejection, timed-out request late-reply isolation, URL redaction and percent-decoding, bare base64 credential parsing, error sanitization, trailing plaintext after `INFO` before STARTTLS, and TLS certificate URL host mismatch.

## [0.1.0] - 2027-01-01

### Added
- Initial standalone release of the pure-Blood NATS client (`nats` package, 0BSD license).
- NATS Core wire codec and synchronous linear `Client` (`connect`, `publish`, `subscribe`, `unsubscribe`, `request`, `ping`).
- Native Blood `tls`/`tls.io` STARTTLS (`tls://` / `nats+tls://`) with caller-selected `tls.Tls` provider and system or custom PEM CA roots.
- JetStream operations: `js_publish` (with `Nats-Msg-Id` and optimistic concurrency headers), `js_pull_fetch`, `js_ack` / `js_ack_sync` / `js_nak` / `js_in_progress` / `js_term`, Direct Get (`js_direct_get_seq`, `js_direct_get_last`, `js_direct_get_next`), `js_delete_msg`, stream/consumer state inspection, and pull consumer creation/deletion.
- JetStream Key-Value Store (ADR-8) operations: `kv_create_bucket`, `kv_delete_bucket`, `kv_bucket_state`, `kv_get`, `kv_get_entry`, `kv_get_revision`, `kv_put`, `kv_create`, `kv_update` (CAS), `kv_delete`, `kv_purge`, and `kv_keys`.
- Nix flake (`blood-nix` checks + dev shell) and GitHub Actions CI.
