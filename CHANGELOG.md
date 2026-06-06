# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2026-06-06

### Added
- Pure Nim HTTP client built from scratch over TCP + TLS
- Zero third-party dependencies, only Nim standard library
- HTTP/1.1 request builder with automatic Host/Content-Length/User-Agent headers
- HTTP/1.1 response parser with chunked transfer encoding support
- HTTPS support via standard library `net` SSL context
- Configurable TLS certificate verification (`insecure()` for debug)
- Server-Sent Events (SSE) incremental parser with callback API
- jQuery-style chained API: `client("url").get().then(...).catch(...)`
- Synchronous and asynchronous APIs, both support HTTPS
- Application-level timeouts for connect, send, and receive
- 82 unit tests covering URL parsing, request building, response parsing, SSE, TLS config, and error handling
- Examples: basic GET, POST JSON, SSE listener, async HTTPS

[0.1.0]: https://github.com/yourusername/sse_nim_http_client/releases/tag/v0.1.0
