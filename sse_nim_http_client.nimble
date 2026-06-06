# Package

version       = "0.1.0"
author        = "SseNimHttpClient"
description   = "纯 Nim 实现的 SSE HTTP 客户端，从零构建 TCP + TLS"
license       = "MIT"
srcDir        = "src"

# Dependencies

requires "nim >= 2.0.0"

# Tasks

task test, "Run tests":
  exec "nim c -r tests/test_basic.nim"
  exec "nim c -r tests/test_sse.nim"
  exec "nim c -r tests/test_https.nim"

task examples, "Build examples":
  exec "nim c examples/basic_get.nim"
  exec "nim c examples/post_json.nim"
  exec "nim c examples/sse_listen.nim"
