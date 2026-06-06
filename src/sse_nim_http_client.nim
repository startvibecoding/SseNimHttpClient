## 主入口 — jQuery 风格链式 HTTP 客户端
## 整合 URL 解析、连接、请求构建、响应解析

import std/[net, tables, strutils, asyncdispatch, asyncnet, json]
import core/[url, connection, request]
import protocols/http11
import ssl/openssl
import streaming/sse

export url, request, http11, sse, openssl

type
  ClientBuilder* = ref object
    url*: Url
    headers*: Table[string, string]
    tlsConfig*: TlsConfig
    timeoutMs*: int

  HttpResult* = ref object
    response*: Response
    error*: ref Exception

## 入口：client("http://example.com")
## jQuery 风格的入口函数
proc client*(urlStr: string): ClientBuilder =
  new(result)
  result.url = parseUrl(urlStr)
  result.headers = initTable[string, string]()
  result.tlsConfig = defaultTlsConfig()
  result.timeoutMs = 30000

## 链式：设置单个头
proc header*(builder: ClientBuilder, key, val: string): ClientBuilder {.discardable.} =
  builder.headers[key.toLowerAscii()] = val
  result = builder

## 链式：批量设置头
proc headers*(builder: ClientBuilder, h: openArray[(string, string)]): ClientBuilder {.discardable.} =
  for (k, v) in h:
    builder.headers[k.toLowerAscii()] = v
  result = builder

## 链式：设置超时（毫秒）
proc timeout*(builder: ClientBuilder, ms: int): ClientBuilder {.discardable.} =
  builder.timeoutMs = ms
  result = builder

## 链式：设置 TLS 配置
proc tls*(builder: ClientBuilder, config: TlsConfig): ClientBuilder {.discardable.} =
  builder.tlsConfig = config
  result = builder

## 链式：跳过 HTTPS 证书验证（调试用）
proc insecure*(builder: ClientBuilder): ClientBuilder {.discardable.} =
  builder.tlsConfig = insecureTlsConfig()
  result = builder

## 内部：执行请求
proc doRequest(builder: ClientBuilder, httpMethod: HttpMethod, body: string = "",
               contentType: string = ""): Response =
  let conn = newConnection(builder.url, builder.timeoutMs)
  try:
    conn.connect()

    # HTTPS 升级
    if builder.url.scheme == "https":
      conn.startTls(builder.tlsConfig)

    let req = newRequest(httpMethod, builder.url)
    for k, v in builder.headers.pairs:
      req.header(k, v)

    if body.len > 0:
      req.setBody(body, contentType)

    let rawReq = $req
    conn.send(rawReq)

    result = readResponse(conn)
  finally:
    conn.close()

## 内部：异步执行请求（支持 HTTPS + 超时）
proc doRequestAsync(builder: ClientBuilder, httpMethod: HttpMethod, body: string = "",
                    contentType: string = ""): Future[Response] {.async.} =
  let url = builder.url
  var sock = newAsyncSocket(AF_INET, SOCK_STREAM, IPPROTO_TCP)

  try:
    # HTTPS：先 wrap SSL 上下文，再 connect（asyncnet.connect 会自动完成 SSL 握手）
    if url.scheme == "https":
      let sslCtx = createNetSslContext(builder.tlsConfig)
      asyncnet.wrapSocket(sslCtx, sock)

    # 异步连接（带超时）
    let connectFut = sock.connect(url.host, Port(url.port))
    if not await withTimeout(connectFut, builder.timeoutMs):
      raise newException(ConnectionError, "connection timeout to " & url.host)

    # 构建并发送请求（带超时）
    let req = newRequest(httpMethod, url)
    for k, v in builder.headers.pairs:
      req.header(k, v)
    if body.len > 0:
      req.setBody(body, contentType)

    let sendFut = sock.send($req)
    if not await withTimeout(sendFut, builder.timeoutMs):
      raise newException(ConnectionError, "send timeout to " & url.host)

    # 读取响应
    new(result)
    result.headers = initTable[string, string]()
    result.body = ""
    result.contentLength = -1
    result.isChunked = false

    # 状态行（带超时）
    let statusFut = sock.recvLine()
    if not await withTimeout(statusFut, builder.timeoutMs):
      raise newException(ConnectionError, "recv timeout from " & url.host)
    let statusLine = statusFut.read()
    if statusLine.len == 0:
      raise newException(IOError, "empty response")
    let parsed = parseStatusLine(statusLine)
    result.version = parsed.version
    result.status = parsed.status
    result.statusText = parsed.statusText

    # 头（带超时）
    while true:
      let lineFut = sock.recvLine()
      if not await withTimeout(lineFut, builder.timeoutMs):
        raise newException(ConnectionError, "recv timeout from " & url.host)
      let line = lineFut.read()
      if line.len == 0 or line == "\r\n" or line == "":
        break
      let (k, v) = parseHeaderLine(line)
      result.headers[k] = v

    # body（带超时）
    if result.headers.hasKey("transfer-encoding"):
      let te = result.headers["transfer-encoding"].toLowerAscii()
      if "chunked" in te:
        result.isChunked = true

    if result.headers.hasKey("content-length"):
      try:
        result.contentLength = result.headers["content-length"].parseInt()
      except ValueError:
        discard

    if result.status == 204 or result.status == 304:
      discard
    elif result.isChunked:
      # async chunked 读取
      while true:
        let sizeFut = sock.recvLine()
        if not await withTimeout(sizeFut, builder.timeoutMs):
          raise newException(ConnectionError, "recv timeout from " & url.host)
        var sizeLine = sizeFut.read().strip()
        let semiPos = sizeLine.find(';')
        if semiPos >= 0:
          sizeLine = sizeLine[0 ..< semiPos]
        var chunkSize: int
        try:
          chunkSize = sizeLine.parseHexInt()
        except ValueError:
          raise newException(ConnectionError, "invalid chunk size: " & sizeLine)
        if chunkSize == 0:
          # trailer
          while true:
            let tFut = sock.recvLine()
            if not await withTimeout(tFut, builder.timeoutMs):
              raise newException(ConnectionError, "recv timeout from " & url.host)
            let tLine = tFut.read()
            if tLine.len == 0 or tLine == "\r\n" or tLine == "":
              break
          break
        let chunkFut = sock.recv(chunkSize)
        if not await withTimeout(chunkFut, builder.timeoutMs):
          raise newException(ConnectionError, "recv timeout from " & url.host)
        result.body.add(chunkFut.read())
        let crlfFut = sock.recvLine()
        if not await withTimeout(crlfFut, builder.timeoutMs):
          raise newException(ConnectionError, "recv timeout from " & url.host)
        discard crlfFut.read()
    elif result.contentLength >= 0:
      if result.contentLength > 0:
        let bodyFut = sock.recv(result.contentLength)
        if not await withTimeout(bodyFut, builder.timeoutMs):
          raise newException(ConnectionError, "recv timeout from " & url.host)
        result.body = bodyFut.read()
    else:
      # 读到关闭
      while true:
        let chunkFut = sock.recv(4096)
        if not await withTimeout(chunkFut, builder.timeoutMs):
          raise newException(ConnectionError, "recv timeout from " & url.host)
        let chunk = chunkFut.read()
        if chunk.len == 0: break
        result.body.add(chunk)

  finally:
    sock.close()

## GET
proc get*(builder: ClientBuilder): HttpResult =
  new(result)
  try:
    result.response = builder.doRequest(HttpGet)
  except Exception as e:
    result.error = e

## GET 异步
proc getAsync*(builder: ClientBuilder): Future[Response] =
  result = builder.doRequestAsync(HttpGet)

## POST
proc post*(builder: ClientBuilder, body: string = "",
           contentType: string = ""): HttpResult =
  new(result)
  try:
    result.response = builder.doRequest(HttpPost, body, contentType)
  except Exception as e:
    result.error = e

## POST 异步
proc postAsync*(builder: ClientBuilder, body: string = "",
                contentType: string = ""): Future[Response] =
  result = builder.doRequestAsync(HttpPost, body, contentType)

## PUT
proc put*(builder: ClientBuilder, body: string = "",
          contentType: string = ""): HttpResult =
  new(result)
  try:
    result.response = builder.doRequest(HttpPut, body, contentType)
  except Exception as e:
    result.error = e

## PUT 异步
proc putAsync*(builder: ClientBuilder, body: string = "",
               contentType: string = ""): Future[Response] =
  result = builder.doRequestAsync(HttpPut, body, contentType)

## DELETE
proc delete*(builder: ClientBuilder): HttpResult =
  new(result)
  try:
    result.response = builder.doRequest(HttpDelete)
  except Exception as e:
    result.error = e

## DELETE 异步
proc deleteAsync*(builder: ClientBuilder): Future[Response] =
  result = builder.doRequestAsync(HttpDelete)

## PATCH
proc patch*(builder: ClientBuilder, body: string = "",
            contentType: string = ""): HttpResult =
  new(result)
  try:
    result.response = builder.doRequest(HttpPatch, body, contentType)
  except Exception as e:
    result.error = e

## PATCH 异步
proc patchAsync*(builder: ClientBuilder, body: string = "",
                 contentType: string = ""): Future[Response] =
  result = builder.doRequestAsync(HttpPatch, body, contentType)

## HEAD
proc head*(builder: ClientBuilder): HttpResult =
  new(result)
  try:
    result.response = builder.doRequest(HttpHead)
  except Exception as e:
    result.error = e

## OPTIONS
proc options*(builder: ClientBuilder): HttpResult =
  new(result)
  try:
    result.response = builder.doRequest(HttpOptions)
  except Exception as e:
    result.error = e

## HttpResult.then — 成功回调
proc then*(res: HttpResult, cb: proc(r: Response)): HttpResult {.discardable.} =
  if res.error == nil and res.response != nil:
    cb(res.response)
  result = res

## HttpResult.catch — 失败回调
proc catch*(res: HttpResult, cb: proc(e: ref Exception)): HttpResult {.discardable.} =
  if res.error != nil:
    cb(res.error)
  result = res

## Response 便捷方法：获取状态码
proc status*(res: Response): int {.inline.} = res.status

## Response 便捷方法：获取 body 文本
proc text*(res: Response): string = res.body

## Response 便捷方法：解析 JSON
proc json*(res: Response): JsonNode =
  if res.body.len == 0:
    return newJNull()
  result = parseJson(res.body)

## Response 便捷方法：获取头
proc header*(res: Response, key: string): string =
  res.getHeader(key)

## 快捷函数：同步 GET
proc get*(urlStr: string): HttpResult =
  result = client(urlStr).get()

## 快捷函数：同步 POST
proc post*(urlStr: string, body: string = "",
           contentType: string = ""): HttpResult =
  result = client(urlStr).post(body, contentType)

## SSE 同步：流式接收事件
proc sse*(builder: ClientBuilder, onEvent: proc(ev: SseEvent),
          onError: proc(e: ref Exception) = nil): HttpResult {.discardable.} =
  new(result)
  try:
    let conn = newConnection(builder.url, builder.timeoutMs)
    try:
      conn.connect()
      if builder.url.scheme == "https":
        conn.startTls(builder.tlsConfig)

      let req = newRequest(HttpGet, builder.url)
      for k, v in builder.headers.pairs:
        req.header(k, v)
      req.header("accept", "text/event-stream")
      req.header("cache-control", "no-cache")

      conn.send($req)
      readSseResponse(conn, onEvent, onError)
    finally:
      conn.close()
  except Exception as e:
    result.error = e
    if onError != nil:
      onError(e)

## SSE 同步（POST）：流式接收事件，支持请求体
proc ssePost*(builder: ClientBuilder, body: string = "",
              contentType: string = "",
              onEvent: proc(ev: SseEvent),
              onError: proc(e: ref Exception) = nil): HttpResult {.discardable.} =
  new(result)
  try:
    let conn = newConnection(builder.url, builder.timeoutMs)
    try:
      conn.connect()
      if builder.url.scheme == "https":
        conn.startTls(builder.tlsConfig)

      let req = newRequest(HttpPost, builder.url)
      for k, v in builder.headers.pairs:
        req.header(k, v)
      req.header("accept", "text/event-stream")
      req.header("cache-control", "no-cache")

      if body.len > 0:
        req.setBody(body, contentType)

      conn.send($req)
      readSseResponse(conn, onEvent, onError)
    finally:
      conn.close()
  except Exception as e:
    result.error = e
    if onError != nil:
      onError(e)
