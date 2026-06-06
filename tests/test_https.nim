import std/[unittest]
import ../src/core/url
import ../src/ssl/openssl

suite "TLS Config":
  test "default config enables verify":
    let cfg = defaultTlsConfig()
    check cfg.insecureSkipVerify == false

  test "insecure config disables verify":
    let cfg = insecureTlsConfig()
    check cfg.insecureSkipVerify == true

suite "HTTPS URL":
  test "https default port":
    let u = parseUrl("https://example.com/")
    check u.port == 443
    check u.scheme == "https"

  test "https custom port":
    let u = parseUrl("https://example.com:9443/")
    check u.port == 9443
