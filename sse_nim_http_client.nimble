# Package

version       = "0.1.0"
author        = "zhenruyan <admin@pkold.com>"
description   = "Pure Nim SSE HTTP client built from scratch over TCP + TLS. Zero third-party dependencies."
license       = "MIT"
srcDir        = "src"

# Dependencies

requires "nim >= 2.0.0"

# Install configuration
skipDirs      = @["tests", "examples"]

# Tasks

task test, "Run all tests":
  exec "nim c -r -d:ssl tests/test_basic.nim"
  exec "nim c -r -d:ssl tests/test_url.nim"
  exec "nim c -r -d:ssl tests/test_request.nim"
  exec "nim c -r -d:ssl tests/test_http11.nim"
  exec "nim c -r -d:ssl tests/test_sse.nim"
  exec "nim c -r -d:ssl tests/test_sse_extended.nim"
  exec "nim c -r -d:ssl tests/test_https.nim"
  exec "nim c -r -d:ssl tests/test_errors.nim"

task examples, "Build example programs":
  exec "nim c -d:ssl examples/basic_get.nim"
  exec "nim c -d:ssl examples/post_json.nim"
  exec "nim c -d:ssl examples/sse_listen.nim"
  exec "nim c -d:ssl examples/async_https.nim"
  exec "nim c -d:ssl examples/openai_sse.nim"
  exec "nim c -d:ssl examples/anthropic_sse.nim"
