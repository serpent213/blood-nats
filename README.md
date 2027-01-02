# blood-nats

A lean, pure-[Blood](https://blood-lang.org) client for **NATS Core**, **JetStream**, and **Key-Value Store (ADR-8)** with native TLS 1.3 support.

> **TLS notice:** `nats` depends on Blood's first-party [`tls` / `tls.io`](https://github.com/anomalyco/blood/tree/main/pkg/tls) packages, which upstream currently marks as pre-alpha and unaudited. `nats` itself is TLS-provider-agnostic — every network call abstracts over Blood's `tls.Tls` capability effect, so callers can switch between `tls.Unaudited` (pure Blood), [`tls.awslc`](https://github.com/anomalyco/blood/tree/main/pkg/tls) (AWS-LC), or `tls.Disabled` (plaintext only) at the call site without changing `nats`.

## Features

- **NATS Core:** `INFO` / `CONNECT`, `PUB` / `HPUB`, `SUB` / `UNSUB`, `PING` / `PONG`, `MSG` / `HMSG`, `NATS/1.0` headers, request/reply with `no_responders`, and streaming `FrameDecoder`.
- **Auth:** URL credentials, explicit `Auth` (user/pass or token), and static credential file loading (`load_auth_file`), with automatic credential redaction in URLs (`redact_url`) and per-user reply inbox scoping (`_INBOX.<user>.<rand>`).
- **TLS 1.3 / STARTTLS:** `tls://` and `nats+tls://` schemes, automatic STARTTLS upgrade when `tls_required` is advertised, system trust store or custom CA PEM (`TlsOptions.ca_file`), and SNI override (`TlsOptions.server_name`).
- **JetStream:**
  - `js_publish` with deduplication (`Nats-Msg-Id`) and optimistic concurrency (`Nats-Expected-Stream`, `Nats-Expected-Last-Sequence`, `Nats-Expected-Last-Subject-Sequence`)
  - Pull consumers: `js_create_pull_consumer`, `js_delete_consumer`, `js_consumer_state`, bounded `js_pull_fetch` (preserving partial batches under `max_ack_pending`)
  - Explicit acknowledgements: `js_ack`, `js_ack_sync`, `js_nak`, `js_nak_delay`, `js_in_progress`, `js_term`, `js_term_sync`
  - Direct Get & stream admin: `js_direct_get_seq`, `js_direct_get_last`, `js_direct_get_next`, `js_delete_msg`, `js_stream_state`
- **Key-Value Store (ADR-8):** `kv_create_bucket`, `kv_delete_bucket`, `kv_bucket_state`, `kv_get`, `kv_get_entry`, `kv_get_revision`, `kv_put`, `kv_create`, `kv_update` (CAS), `kv_delete`, `kv_purge`, and `kv_keys` — interoperable with `nats kv`.
- **Linear, capability-scoped design:** `nats.Client` is a `linear struct` (enforcing explicit `close()`), synchronous, and requires no hidden background threads or scheduler capabilities.

## Scope & non-goals (v0.1.5)

`nats` intentionally stays small and explicit:

- **Single-connection client:** No built-in background auto-reconnect or cluster failover. Dropped connections fail with `NatsError.Closed` / `NatsError.Io` so callers can apply their own reconnect and backoff strategy.
- A write failure closes the transport because part of the frame may have reached the server. Close the client and reconnect. Read timeouts alone leave the connection usable.
- NATS `-ERR` frames carry no request ID. When waiting for a particular subscription or request, the client retains the first pending error. Retrieve it with `take_async_error()` or the next connection-wide `ping()` or `next_msg()`. A denied request may time out. JetStream errors in replies are still request-specific.
- **Not yet implemented:** NKey/JWT `.creds` authentication, push consumers, streaming KV watchers, and JetStream Object Store.

## Installation

Add `nats` to your `package.blood` and grant its transitive `tls` / `tls.io` capabilities in `package.blood` (standalone) or `workspace.blood` (workspace):

```blood
Package {
    name: "my_app"
    entry: "my_app.main"
    deps: [
        Dep {
            name: "nats"
            source: .Git {
                url: "https://git.teralink.net/self/blood-nats.git"
                tag: "v0.1.5"
            }
            caps: [.Clock, .Fs, .Net, .Random]
        }
        Dep { name: "tls", source: .Blood, caps: [.Fs] }
    ]
    grants: [
        Grant { via: ["nats", "tls.io"], source: .Blood, caps: [.Fs, .Net] }
    ]
}
```

Then lock dependencies:

```sh
blood pkg lock
```

## Quick start

```blood
namespace my_app

pub fn main() -> u8 {
    // Swap `tls.Unaudited` for `tls.awslc` or `tls.Disabled` as needed.
    provide { std.sys.Host, tls.Unaudited } {
        try {
            run()?
            0u8
        } catch {
            e => {
                std.sys.Stdio.eprintln("error: ${e.message()}")
                1u8
            },
        }
    }
}

priv fn run() needs {
    std.sys.Net,
    std.sys.Dns,
    std.sys.Random,
    std.sys.Poll,
    std.sys.Clock,
    std.sys.Fs,
    std.sys.TlsRoots,
    std.sys.Stdio,
    tls.Tls,
} fails { nats.NatsError, std.Malformed } {
    let client = nats.Client.connect_with_options(
        "tls://127.0.0.1:4222",
        .Some("my-app"),
        .None,
        nats.TlsOptions { ca_file: .Some("/path/to/ca.pem") },
    )?
    defer client.close()

    // Core publish
    client.publish("greetings.world", std.bytes.of_str("hello").view_of())?

    // Key-Value Store (ADR-8)
    let _ = client.kv_create_bucket(nats.KvBucketConfig {
        bucket: "CONFIG",
        history: 5u64,
        storage: "memory",
    })?
    let rev = client.kv_put("CONFIG", "mode", std.bytes.of_str("active").view_of())?
    let entry = client.kv_get("CONFIG", "mode")?
    std.sys.Stdio.println("mode=${entry.value_text()?} (rev ${rev})")
}
```

## Testing

Run the same checks as CI from the repository root.

```sh
nix develop --command precommit
```

Inside `nix develop`, `precommit` runs `nix flake check` (package build, type checks, lint, unit and mock TLS tests), then `test-live`. Run `test-live` on its own to repeat the Blood suite with the live NATS tests enabled and verdict caching disabled. It starts a disposable JetStream server on a free loopback port and removes its data on exit.

For an offline run with Blood alone, use `blood check && blood lint && blood test`. To use an existing test broker with JetStream enabled, run

```sh
NATS_URL=nats://127.0.0.1:4222 NATS_LIVE_TEST=1 BLOOD_NO_VERDICT_CACHE=1 blood test
```

## License

0BSD — see [LICENSE](LICENSE).
