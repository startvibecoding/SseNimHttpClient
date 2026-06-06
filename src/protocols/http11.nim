## HTTP/1.1 响应解析器
## 支持状态行、头解析、Content-Length、chunked 解码、流式读取

import std/[strutils, tables]
import ../core/connection

type
  Response* = ref object
    status*: int
    statusText*: string
    headers*: Table[string, string]
    body*: string
    isChunked*: bool
    contentLength*: int
    version*: string

  ResponseError* = object of IOError

## 解析状态行: HTTP/1.1 200 OK
proc parseStatusLine*(line: string): tuple[version: string, status: int, statusText: string] =
  var idx = 0

  # version
  var spacePos = line.find(' ')
  if spacePos < 0:
    raise newException(ResponseError, "invalid status line: " & line)
  result.version = line[0 ..< spacePos]
  idx = spacePos + 1

  # status code
  spacePos = line.find(' ', idx)
  if spacePos < 0:
    # 可能没有 status text
    let codeStr = line[idx .. ^1].strip()
    try:
      result.status = codeStr.parseInt()
    except ValueError:
      raise newException(ResponseError, "invalid status code: " & codeStr)
    result.statusText = ""
  else:
    let codeStr = line[idx ..< spacePos]
    try:
      result.status = codeStr.parseInt()
    except ValueError:
      raise newException(ResponseError, "invalid status code: " & codeStr)
    result.statusText = line[spacePos + 1 .. ^1]

## 解析头行: Key: Value
proc parseHeaderLine*(line: string): tuple[key: string, val: string] =
  let colonPos = line.find(':')
  if colonPos < 0:
    raise newException(ResponseError, "invalid header line: " & line)
  result.key = line[0 ..< colonPos].toLowerAscii().strip()
  result.val = line[colonPos + 1 .. ^1].strip()

## 读取 chunked body
proc readChunkedBody*(conn: Connection): string =
  result = ""
  while true:
    # 读取 chunk size
    let sizeLine = conn.recvLine()
    if sizeLine.len == 0:
      raise newException(ResponseError, "unexpected end of chunked body")

    var hexSize = sizeLine.strip()
    # 可能包含 chunk-ext，取 ; 前部分
    let semiPos = hexSize.find(';')
    if semiPos >= 0:
      hexSize = hexSize[0 ..< semiPos]

    var chunkSize: int
    try:
      chunkSize = hexSize.parseHexInt()
    except ValueError:
      raise newException(ResponseError, "invalid chunk size: " & hexSize)

    if chunkSize == 0:
      # 读取 trailer 头（可选）
      while true:
        let trailerLine = conn.recvLine()
        if trailerLine.len == 0 or trailerLine == "\r\n" or trailerLine == "":
          break
      break

    # 读取 chunk data
    let chunk = conn.recvExact(chunkSize)
    result.add(chunk)

    # 读取 chunk 后的 CRLF
    let crlf = conn.recvLine()
    if crlf.len == 0:
      raise newException(ResponseError, "missing chunk CRLF")

## 读到连接关闭
proc readUntilClose*(conn: Connection): string =
  result = ""
  while conn.isConnected:
    let chunk = conn.recv(4096)
    if chunk.len == 0:
      break
    result.add(chunk)

## 从连接读取完整响应（同步）
proc readResponse*(conn: Connection): Response =
  new(result)
  result.headers = initTable[string, string]()
  result.body = ""
  result.contentLength = -1
  result.isChunked = false

  # 读取状态行
  let statusLine = conn.recvLine()
  if statusLine.len == 0:
    raise newException(ResponseError, "empty response, connection closed")

  let parsed = parseStatusLine(statusLine)
  result.version = parsed.version
  result.status = parsed.status
  result.statusText = parsed.statusText

  # 读取头
  while true:
    let headerLine = conn.recvLine()
    if headerLine.len == 0:
      raise newException(ResponseError, "unexpected end of headers")
    if headerLine == "\r\n" or headerLine == "":
      break
    let (k, v) = parseHeaderLine(headerLine)
    result.headers[k] = v

  # 判断 body 读取方式
  if result.headers.hasKey("transfer-encoding"):
    let te = result.headers["transfer-encoding"].toLowerAscii()
    if "chunked" in te:
      result.isChunked = true

  if result.headers.hasKey("content-length"):
    try:
      result.contentLength = result.headers["content-length"].parseInt()
    except ValueError:
      raise newException(ResponseError, "invalid Content-Length: " & result.headers["content-length"])

  # 读取 body
  if result.status == 204 or result.status == 304:
    # 无 body
    discard
  elif result.isChunked:
    result.body = readChunkedBody(conn)
  elif result.contentLength >= 0:
    if result.contentLength > 0:
      result.body = conn.recvExact(result.contentLength)
  else:
    # 无 Content-Length 且非 chunked，读到连接关闭
    result.body = readUntilClose(conn)

## 流式读取：逐块回调
proc readBodyChunks*(conn: Connection, callback: proc(chunk: string)) =
  # 根据 Content-Length 或 chunked 分块回调
  if conn.isConnected:
    var chunk = conn.recv(4096)
    while chunk.len > 0:
      callback(chunk)
      chunk = conn.recv(4096)

## 便捷方法：获取头值
proc getHeader*(res: Response, key: string): string =
  res.headers.getOrDefault(key.toLowerAscii(), "")

## 便捷方法：检查是否有指定头
proc hasHeader*(res: Response, key: string): bool =
  res.headers.hasKey(key.toLowerAscii())

## 便捷方法：判断响应是否成功 (2xx)
proc isOk*(res: Response): bool {.inline.} =
  result = res.status >= 200 and res.status < 300
