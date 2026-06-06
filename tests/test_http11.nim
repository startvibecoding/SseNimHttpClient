import std/[unittest, tables]
import ../src/protocols/http11

suite "Status Line Parsing":
  test "parse 200 OK":
    let parsed = parseStatusLine("HTTP/1.1 200 OK")
    check parsed.version == "HTTP/1.1"
    check parsed.status == 200
    check parsed.statusText == "OK"

  test "parse 404 Not Found":
    let parsed = parseStatusLine("HTTP/1.1 404 Not Found")
    check parsed.status == 404
    check parsed.statusText == "Not Found"

  test "parse 204 No Content":
    let parsed = parseStatusLine("HTTP/1.1 204 No Content")
    check parsed.status == 204

  test "parse 500 Internal Server Error":
    let parsed = parseStatusLine("HTTP/1.1 500 Internal Server Error")
    check parsed.status == 500

  test "parse status without text":
    let parsed = parseStatusLine("HTTP/1.1 301")
    check parsed.status == 301
    check parsed.statusText == ""

  test "invalid status line raises error":
    expect ResponseError:
      discard parseStatusLine("INVALID")

  test "invalid status code raises error":
    expect ResponseError:
      discard parseStatusLine("HTTP/1.1 abc OK")

suite "Header Line Parsing":
  test "parse Content-Type":
    let (k, v) = parseHeaderLine("Content-Type: application/json")
    check k == "content-type"
    check v == "application/json"

  test "parse header with spaces in value":
    let (k, v) = parseHeaderLine("X-Message: hello world")
    check k == "x-message"
    check v == "hello world"

  test "parse header with empty value":
    let (k, v) = parseHeaderLine("X-Empty: ")
    check k == "x-empty"
    check v == ""

  test "parse header case insensitive":
    let (k, v) = parseHeaderLine("CONTENT-LENGTH: 1024")
    check k == "content-length"

  test "invalid header line raises error":
    expect ResponseError:
      discard parseHeaderLine("no-colon-here")

suite "Response Helpers":
  test "isOk returns true for 200":
    let res = Response()
    res.status = 200
    check res.isOk == true

  test "isOk returns true for 201":
    let res = Response()
    res.status = 201
    check res.isOk == true

  test "isOk returns false for 404":
    let res = Response()
    res.status = 404
    check res.isOk == false

  test "isOk returns false for 500":
    let res = Response()
    res.status = 500
    check res.isOk == false

  test "isOk returns false for 199":
    let res = Response()
    res.status = 199
    check res.isOk == false

  test "isOk returns false for 300":
    let res = Response()
    res.status = 300
    check res.isOk == false

  test "getHeader case insensitive":
    let res = Response()
    res.headers = {"content-type": "application/json"}.toTable
    check res.getHeader("Content-Type") == "application/json"
    check res.getHeader("CONTENT-TYPE") == "application/json"

  test "hasHeader finds existing":
    let res = Response()
    res.headers = {"x-auth": "token"}.toTable
    check res.hasHeader("X-Auth") == true

  test "hasHeader misses missing":
    let res = Response()
    res.headers = {"x-auth": "token"}.toTable
    check res.hasHeader("Missing") == false
