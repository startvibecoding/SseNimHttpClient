import std/[unittest, strutils]
import ../src/core/request

suite "Request Builder":
  test "build GET request":
    let req = newRequest(HttpGet, "http://example.com/test")
    req.header("accept", "application/json")
    let raw = $req
    check "GET /test HTTP/1.1" in raw
    check "host: example.com" in raw.toLowerAscii
    check "accept: application/json" in raw.toLowerAscii
    check "connection: close" in raw.toLowerAscii

  test "build POST request with JSON body":
    let req = newRequest(HttpPost, "http://example.com/api")
    req.setJsonBody("""{"key":"value"}""")
    let raw = $req
    check "POST /api HTTP/1.1" in raw
    check "content-type: application/json" in raw.toLowerAscii
    check "content-length: 15" in raw.toLowerAscii

  test "build PUT request":
    let req = newRequest(HttpPut, "http://example.com/resource/1")
    req.setBody("updated", "text/plain")
    let raw = $req
    check "PUT /resource/1 HTTP/1.1" in raw
    check "content-type: text/plain" in raw.toLowerAscii

  test "build DELETE request":
    let req = newRequest(HttpDelete, "http://example.com/resource/1")
    let raw = $req
    check "DELETE /resource/1 HTTP/1.1" in raw

  test "build HEAD request":
    let req = newRequest(HttpHead, "http://example.com/")
    let raw = $req
    check "HEAD / HTTP/1.1" in raw

  test "build OPTIONS request":
    let req = newRequest(HttpOptions, "http://example.com/")
    let raw = $req
    check "OPTIONS / HTTP/1.1" in raw

  test "build PATCH request":
    let req = newRequest(HttpPatch, "http://example.com/resource")
    req.setFormBody("name=test")
    let raw = $req
    check "PATCH /resource HTTP/1.1" in raw
    check "content-type: application/x-www-form-urlencoded" in raw.toLowerAscii

  test "request auto-adds user-agent":
    let req = newRequest(HttpGet, "http://example.com/")
    let raw = $req
    check "user-agent: ssenimhttpclient/0.1.0" in raw.toLowerAscii

  test "request auto-adds accept header":
    let req = newRequest(HttpGet, "http://example.com/")
    let raw = $req
    check "accept: */*" in raw.toLowerAscii

  test "request auto-adds host header with port":
    let req = newRequest(HttpGet, "http://example.com:8080/")
    let raw = $req
    check "host: example.com:8080" in raw.toLowerAscii

  test "request does not duplicate content-length":
    let req = newRequest(HttpPost, "http://example.com/")
    req.setBody("test")
    req.setBody("test2")
    let raw = $req
    let count = raw.toLowerAscii.count("content-length")
    check count == 1

  test "headers batch set":
    let req = newRequest(HttpGet, "http://example.com/")
    req.headers({"X-Custom": "1", "X-Other": "2"})
    let raw = $req
    check "x-custom: 1" in raw.toLowerAscii
    check "x-other: 2" in raw.toLowerAscii

  test "getHeader returns correct value":
    let req = newRequest(HttpGet, "http://example.com/")
    req.header("X-Test", "value")
    check req.getHeader("x-test") == "value"
    check req.getHeader("nonexistent") == ""

  test "hasHeader checks correctly":
    let req = newRequest(HttpGet, "http://example.com/")
    req.header("X-Test", "value")
    check req.hasHeader("x-test") == true
    check req.hasHeader("nonexistent") == false
