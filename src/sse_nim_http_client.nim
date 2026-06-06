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

## 内部：异步执行请求
proc doRequestAsync(builder: ClientBuilder, httpMethod: HttpMethod, body: string = "",
                    contentType: string = ""): Future[Response] {.async.} =
  # 异步实现使用 asyncnet
  let url = builder.url
  var sock: AsyncSocket

  try:
    sock = newAsyncSocket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
    await sock.connect(url.host, Port(url.port))

    # HTTPS：Nim 标准库的 async SSL 支持有限，v0.1 先使用同步 SSL
    # 或者通过异步包装同步连接
    # 这里我们使用同步方式在异步上下文中执行
    # 注意：这在 io 密集型场景会阻塞事件循环
    # v0.2 会重写为完全异步
    if url.scheme == "https":
      # 先简化：异步仅支持 HTTP，HTTPS 抛异常提示
      raise newException(IOError, "async HTTPS not yet supported in v0.1, use sync API")

    let req = newRequest(httpMethod, url)
    for k, v in builder.headers.pairs:
      req.header(k, v)
    if body.len > 0:
      req.setBody(body, contentType)

    await sock.send($req)

    # 读取响应
    new(result)
    result.headers = initTable[string, string]()
    result.body = ""
    result.contentLength = -1
    result.isChunked = false

    # 状态行
    let statusLine = await sock.recvLine()
    if statusLine.len == 0:
      raise newException(IOError, "empty response")
    let parsed = parseStatusLine(statusLine)
    result.version = parsed.version
    result.status = parsed.status
    result.statusText = parsed.statusText

    # 头
    while true:
      let line = await sock.recvLine()
      if line.len == 0 or line == "\r\n" or line == "":
        break
      let (k, v) = parseHeaderLine(line)
      result.headers[k] = v

    # body
    if result.headers.hasKey("content-length"):
      try:
        result.contentLength = result.headers["content-length"].parseInt()
      except ValueError:
        discard
      if result.contentLength > 0:
        result.body = await sock.recv(result.contentLength)
    else:
      # 读到关闭
      while true:
        let chunk = await sock.recv(4096)
        if chunk.len == 0: break
        result.body.add(chunk)

  finally:
    if sock != nil:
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
