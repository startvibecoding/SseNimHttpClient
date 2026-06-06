import std/[unittest, tables, strutils]
import ../src/core/url

suite "URL Parsing":
  test "parse http URL with all parts":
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

  test "parse URL with query only":
    let u = parseUrl("http://example.com?q=1")
    check u.path == "/"
    check u.query["q"] == "1"

  test "parse URL with fragment only":
    let u = parseUrl("http://example.com#section")
    check u.path == "/"
    check u.fragment == "section"

  test "parse URL with userinfo (ignored)":
    let u = parseUrl("http://user:pass@example.com/path")
    check u.host == "example.com"
    check u.path == "/path"

  test "parse URL with deep path":
    let u = parseUrl("http://example.com/a/b/c/d")
    check u.path == "/a/b/c/d"

  test "parse URL scheme is lowercased":
    let u = parseUrl("HTTP://Example.COM/")
    check u.scheme == "http"
    check u.host == "example.com"

  test "parse URL with no query keys has empty table":
    let u = parseUrl("http://example.com/path")
    check u.query.len == 0

suite "URL Serialization":
  test "URL to string with non-default port":
    let u = parseUrl("http://example.com:8080/test?q=1")
    check $u == "http://example.com:8080/test?q=1"

  test "default port URL omits port in string":
    let u = parseUrl("http://example.com/test")
    check $u == "http://example.com/test"

  test "https default port omits port":
    let u = parseUrl("https://example.com/secure")
    check $u == "https://example.com/secure"

  test "URL with fragment serializes correctly":
    let u = parseUrl("http://example.com:8080/test#frag")
    check $u == "http://example.com:8080/test#frag"

  test "newUrl constructor":
    let u = newUrl("https", "api.example.com", path="/v1/users")
    check u.scheme == "https"
    check u.host == "api.example.com"
    check u.port == 443
    check u.path == "/v1/users"

  test "newUrl with custom port":
    let u = newUrl("http", "localhost", 3000, "/api")
    check $u == "http://localhost:3000/api"

suite "URL Query Handling":
  test "parseQuery with multiple pairs":
    let q = parseQuery("a=1&b=2&c=3")
    check q["a"] == "1"
    check q["b"] == "2"
    check q["c"] == "3"

  test "parseQuery with empty value":
    let q = parseQuery("key=")
    check q["key"] == ""

  test "parseQuery with key only":
    let q = parseQuery("flag")
    check q["flag"] == ""

  test "parseQuery empty string":
    let q = parseQuery("")
    check q.len == 0

  test "encodeQuery roundtrip":
    let q = {"name": "nim", "version": "2.0"}.toTable
    let encoded = encodeQuery(q)
    check encoded.contains("name=nim")
    check encoded.contains("version=2.0")

  test "requestTarget with query":
    let u = parseUrl("http://example.com/api?foo=bar")
    check u.requestTarget == "/api?foo=bar"

suite "URL Error Handling":
  test "missing scheme raises UrlError":
    expect UrlError:
      discard parseUrl("example.com/path")

  test "unknown scheme raises UrlError":
    expect UrlError:
      discard parseUrl("ftp://example.com/path")

  test "invalid port raises UrlError":
    expect UrlError:
      discard parseUrl("http://example.com:abc/path")
