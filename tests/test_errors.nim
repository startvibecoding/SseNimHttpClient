import std/[unittest]
import ../src/core/url
import ../src/protocols/http11

suite "URL Error Cases":
  test "missing scheme":
    expect UrlError:
      discard parseUrl("example.com/path")

  test "no scheme separator":
    expect UrlError:
      discard parseUrl("httpexample.com")

  test "invalid port non-numeric":
    expect UrlError:
      discard parseUrl("http://example.com:abc/")

  test "port zero triggers scheme error (port 0 is reserved)":
    expect UrlError:
      discard parseUrl("http://example.com:0/")

  test "unknown scheme":
    expect UrlError:
      discard parseUrl("ftp://example.com/")

suite "HTTP Response Error Cases":
  test "invalid status line no spaces":
    expect ResponseError:
      discard parseStatusLine("HTTP/1.1200OK")

  test "invalid status line empty":
    expect ResponseError:
      discard parseStatusLine("")

  test "invalid status code":
    expect ResponseError:
      discard parseStatusLine("HTTP/1.1 abc OK")

  test "invalid header no colon":
    expect ResponseError:
      discard parseHeaderLine("no-colon-here")

  test "empty header line":
    expect ResponseError:
      discard parseHeaderLine("")
