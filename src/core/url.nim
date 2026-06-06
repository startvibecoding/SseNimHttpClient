## URL 解析器
## 支持协议、主机、端口、路径、查询参数、片段的解析与构建

import std/[strutils, tables]

type
  Url* = object
    scheme*: string
    host*: string
    port*: int
    path*: string
    query*: Table[string, string]
    fragment*: string
    rawQuery*: string

  UrlError* = object of ValueError

const
  DefaultHttpPort* = 80
  DefaultHttpsPort* = 443

## 判断是否为默认端口
proc isDefaultPort*(url: Url): bool {.inline.} =
  case url.scheme.toLowerAscii()
  of "http": url.port == DefaultHttpPort
  of "https": url.port == DefaultHttpsPort
  else: false

## 从 scheme 推断默认端口
proc defaultPortForScheme*(scheme: string): int {.inline.} =
  case scheme.toLowerAscii()
  of "http": DefaultHttpPort
  of "https": DefaultHttpsPort
  else: 0

## 解析 query string 为 Table
proc parseQuery*(queryStr: string): Table[string, string] =
  result = initTable[string, string]()
  if queryStr.len == 0: return
  for pair in queryStr.split('&'):
    let parts = pair.split('=', maxsplit = 1)
    if parts.len == 2:
      result[parts[0]] = parts[1]
    elif parts.len == 1 and parts[0].len > 0:
      result[parts[0]] = ""

## 序列化 query Table 为字符串
proc encodeQuery*(query: Table[string, string]): string =
  var parts: seq[string]
  for key, val in query.pairs:
    if val.len > 0:
      parts.add(key & "=" & val)
    else:
      parts.add(key)
  result = parts.join("&")

## 从字符串解析 URL
proc parseUrl*(urlStr: string): Url =
  var s = urlStr
  var idx = 0

  # scheme
  var schemeEnd = s.find("://")
  if schemeEnd < 0:
    raise newException(UrlError, "invalid URL, missing scheme: " & urlStr)
  result.scheme = s[0 ..< schemeEnd].toLowerAscii()
  idx = schemeEnd + 3

  #  authority: host[:port]
  var authorityEnd = s.find('/', idx)
  if authorityEnd < 0: authorityEnd = s.find('?', idx)
  if authorityEnd < 0: authorityEnd = s.find('#', idx)
  if authorityEnd < 0: authorityEnd = s.len

  var authority = s[idx ..< authorityEnd]
  idx = authorityEnd

  # 检查 userinfo (忽略)
  var atPos = authority.rfind('@')
  if atPos >= 0:
    authority = authority[atPos + 1 .. ^1]

  # host 和 port
  var colonPos = authority.rfind(':')
  if colonPos >= 0 and colonPos > 0:
    let portStr = authority[colonPos + 1 .. ^1]
    try:
      result.port = portStr.parseInt()
    except ValueError:
      raise newException(UrlError, "invalid port in URL: " & portStr)
    result.host = authority[0 ..< colonPos].toLowerAscii()
  else:
    result.host = authority.toLowerAscii()
    result.port = defaultPortForScheme(result.scheme)

  if result.port == 0:
    raise newException(UrlError, "unknown scheme, cannot determine port: " & result.scheme)

  # path
  if idx < s.len and s[idx] == '/':
    var pathEnd = s.find('?', idx)
    if pathEnd < 0: pathEnd = s.find('#', idx)
    if pathEnd < 0: pathEnd = s.len
    result.path = s[idx ..< pathEnd]
    idx = pathEnd
  else:
    result.path = "/"

  # query
  if idx < s.len and s[idx] == '?':
    var queryEnd = s.find('#', idx)
    if queryEnd < 0: queryEnd = s.len
    result.rawQuery = s[idx + 1 ..< queryEnd]
    result.query = parseQuery(result.rawQuery)
    idx = queryEnd

  # fragment
  if idx < s.len and s[idx] == '#':
    result.fragment = s[idx + 1 .. ^1]

## URL 序列化为字符串
proc `$`*(url: Url): string =
  result = url.scheme & "://" & url.host
  if not url.isDefaultPort():
    result.add(":" & $url.port)
  result.add(url.path)
  if url.rawQuery.len > 0:
    result.add("?" & url.rawQuery)
  elif url.query.len > 0:
    result.add("?" & encodeQuery(url.query))
  if url.fragment.len > 0:
    result.add("#" & url.fragment)

## 便捷构造函数
proc newUrl*(scheme, host: string, port: int = 0, path: string = "/",
             query: Table[string, string] = initTable[string, string](),
             fragment: string = ""): Url =
  result.scheme = scheme.toLowerAscii()
  result.host = host.toLowerAscii()
  result.port = if port == 0: defaultPortForScheme(scheme) else: port
  result.path = if path.len == 0 or path[0] != '/': "/" & path else: path
  result.query = query
  result.fragment = fragment

## 构建完整请求目标（path + query）
proc requestTarget*(url: Url): string =
  result = url.path
  if url.query.len > 0:
    result.add("?" & encodeQuery(url.query))
  elif url.rawQuery.len > 0:
    result.add("?" & url.rawQuery)
