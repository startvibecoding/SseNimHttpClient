import std/[unittest, tables, strutils]
import ../src/core/[url, connection, request]
import ../src/protocols/http11

suite "URL Parser":
  test "parse http URL":
    let u = parseUrl("http://example.com/path?foo=bar&baz=qux#frag")
    check u.scheme == "http"
    check u.host == "example.com"
    check u.port == 80
    check u.path == "/path"
    check u.query["foo"] == "bar"
    check u.query["baz"] == "qux"
    check u.fragment == "frag"

  test "parse https URL with non-default port":
    let u = parseUrl("https://example.com:8443/api")
    check u.scheme == "https"
    check u.port == 8443
    check u.path == "/api"

  test "parse URL with no path":
    let u = parseUrl("http://example.com")
    check u.path == "/"

  test "URL to string":
    let u = parseUrl("http://example.com:8080/test?q=1")
    check $u == "http://example.com:8080/test?q=1"

  test "default port URL to string omits port":
    let u = parseUrl("http://example.com/test")
    check $u == "http://example.com/test"

suite "Request Builder":
  test "build GET request":
    let req = newRequest(HttpGet, "http://example.com/test")
    req.header("accept", "application/json")
    let raw = $req
    check "GET /test HTTP/1.1" in raw
    check "host: example.com" in raw.toLowerAscii
    check "accept: application/json" in raw.toLowerAscii

  test "build POST request with body":
    let req = newRequest(HttpPost, "http://example.com/api")
    req.setJsonBody("""{"key":"value"}""")
    let raw = $req
    check "POST /api HTTP/1.1" in raw
    check "content-type: application/json" in raw.toLowerAscii
    check "content-length: 15" in raw.toLowerAscii

suite "Response Parser":
  test "parse status line":
    let parsed = parseStatusLine("HTTP/1.1 200 OK")
    check parsed.version == "HTTP/1.1"
    check parsed.status == 200
    check parsed.statusText == "OK"

  test "parse header line":
    let (k, v) = parseHeaderLine("Content-Type: application/json")
    check k == "content-type"
    check v == "application/json"
