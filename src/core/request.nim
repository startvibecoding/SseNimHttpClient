## HTTP 请求构建器
## 支持方法、头、body 的构建与序列化

import std/[strutils, tables]
import url

type
  HttpMethod* = enum
    HttpGet = "GET"
    HttpPost = "POST"
    HttpPut = "PUT"
    HttpDelete = "DELETE"
    HttpPatch = "PATCH"
    HttpHead = "HEAD"
    HttpOptions = "OPTIONS"

  Request* = ref object
    httpMethod*: HttpMethod
    url*: Url
    headers*: Table[string, string]
    body*: string

  RequestError* = object of ValueError

## 创建新请求
proc newRequest*(httpMethod: HttpMethod, url: Url): Request =
  new(result)
  result.httpMethod = httpMethod
  result.url = url
  result.headers = initTable[string, string]()
  result.body = ""

## 便捷构造函数
proc newRequest*(httpMethod: HttpMethod, urlStr: string): Request =
  newRequest(httpMethod, parseUrl(urlStr))

## 添加/设置单个头（大小写不敏感覆盖）
proc header*(req: Request, key, val: string): Request {.discardable.} =
  req.headers[key.toLowerAscii()] = val
  result = req

## 批量添加头
proc headers*(req: Request, h: openArray[(string, string)]): Request {.discardable.} =
  for (k, v) in h:
    req.headers[k.toLowerAscii()] = v
  result = req

## 设置请求体
proc setBody*(req: Request, body: string, contentType: string = ""): Request {.discardable.} =
  req.body = body
  if contentType.len > 0:
    req.headers["content-type"] = contentType
  req.headers["content-length"] = $body.len
  result = req

## 设置 JSON 请求体
proc setJsonBody*(req: Request, jsonStr: string): Request {.discardable.} =
  result = req.setBody(jsonStr, "application/json")

## 设置表单请求体
proc setFormBody*(req: Request, formData: string): Request {.discardable.} =
  result = req.setBody(formData, "application/x-www-form-urlencoded")

## 自动补全必要头
proc finalize*(req: Request) =
  if "host" notin req.headers:
    var hostVal = req.url.host
    if not req.url.isDefaultPort:
      hostVal.add(":" & $req.url.port)
    req.headers["host"] = hostVal

  if "user-agent" notin req.headers:
    req.headers["user-agent"] = "SseNimHttpClient/0.1.0"

  if "accept" notin req.headers:
    req.headers["accept"] = "*/*"

  if "connection" notin req.headers:
    req.headers["connection"] = "close"

  if req.body.len > 0 and "content-length" notin req.headers:
    req.headers["content-length"] = $req.body.len

## 序列化为原始 HTTP 请求字符串
proc `$`*(req: Request): string =
  req.finalize()

  # 请求行: METHOD path HTTP/1.1
  result = $req.httpMethod & " " & req.url.requestTarget & " HTTP/1.1\r\n"

  # 头
  for key, val in req.headers.pairs:
    result.add(key & ": " & val & "\r\n")

  # 空行
  result.add("\r\n")

  # body
  if req.body.len > 0:
    result.add(req.body)

## 获取指定头值
proc getHeader*(req: Request, key: string): string =
  req.headers.getOrDefault(key.toLowerAscii(), "")

## 检查是否有指定头
proc hasHeader*(req: Request, key: string): bool =
  req.headers.hasKey(key.toLowerAscii())
