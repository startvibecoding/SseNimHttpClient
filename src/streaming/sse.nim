## SSE (Server-Sent Events) 流式解析器
## 增量式解析，支持 event/data/id/retry 字段
## RFC 6202

import std/[strutils, options]
import ../core/connection

type
  SseEvent* = object
    event*: string   ## 事件类型（默认 "message"）
    data*: string    ## 事件数据（多行以 \n 拼接）
    id*: string      ## 事件 ID
    retry*: int      ## 重连间隔（毫秒）

  SseParser* = ref object
    buffer*: string
    currentEvent*: SseEvent

  SseError* = object of IOError

## 创建 SSE 解析器
proc newSseParser*(): SseParser =
  new(result)
  result.buffer = ""
  result.currentEvent = SseEvent(event: "message", data: "", id: "", retry: -1)

## 重置当前事件
proc resetEvent(parser: SseParser) =
  parser.currentEvent = SseEvent(event: "message", data: "", id: "", retry: -1)

## 处理已完整接收的一行
proc processLine(parser: SseParser, line: string): Option[SseEvent] =
  ## 返回 Some(event) 当事件被触发时，否则 None
  if line.len == 0:
    # 空行触发事件
    if parser.currentEvent.data.len > 0 or parser.currentEvent.id.len > 0:
      result = some(parser.currentEvent)
    parser.resetEvent()
    return

  # 忽略注释行（以 : 开头）
  if line[0] == ':':
    return

  # 按第一个 : 分割字段名和值
  let colonPos = line.find(':')
  if colonPos < 0:
    # 没有 colon，整个行是字段名，值为空
    return

  let field = line[0 ..< colonPos]
  var value = ""
  if colonPos + 1 < line.len:
    value = line[colonPos + 1 .. ^1]
    # 如果值以空格开头，去掉第一个空格
    if value.len > 0 and value[0] == ' ':
      value = value[1 .. ^1]

  case field
  of "event":
    parser.currentEvent.event = value
  of "data":
    if parser.currentEvent.data.len > 0:
      parser.currentEvent.data.add("\n")
    parser.currentEvent.data.add(value)
  of "id":
    parser.currentEvent.id = value
  of "retry":
    try:
      parser.currentEvent.retry = value.parseInt()
    except ValueError:
      discard
  else:
    # 未知字段，忽略
    discard

## 向解析器喂入新数据，返回已完整解析的事件列表
proc feed*(parser: SseParser, data: string): seq[SseEvent] =
  parser.buffer.add(data)

  var lineEnd: int
  while true:
    let crlfPos = parser.buffer.find("\r\n")
    let lfPos = parser.buffer.find('\n')

    if crlfPos >= 0 and (lfPos < 0 or crlfPos < lfPos):
      lineEnd = crlfPos
      let line = parser.buffer[0 ..< lineEnd]
      parser.buffer = parser.buffer[lineEnd + 2 .. ^1]
      let ev = parser.processLine(line)
      if ev.isSome:
        result.add(ev.get)
    elif lfPos >= 0:
      lineEnd = lfPos
      let line = parser.buffer[0 ..< lineEnd]
      parser.buffer = parser.buffer[lineEnd + 1 .. ^1]
      let ev = parser.processLine(line)
      if ev.isSome:
        result.add(ev.get)
    else:
      break

## 同步 SSE：从已连接的流式响应中读取事件
## 连接必须已经发送了 SSE 请求（Accept: text/event-stream）
proc readSse*(conn: Connection, onEvent: proc(ev: SseEvent), onError: proc(e: ref Exception) = nil) =
  let parser = newSseParser()
  try:
    while conn.isConnected:
      let chunk = conn.recv(4096)
      if chunk.len == 0:
        break
      let events = parser.feed(chunk)
      for ev in events:
        onEvent(ev)
    # 处理缓冲区中剩余的数据（可能没有尾随空行）
    if parser.buffer.len > 0 or parser.currentEvent.data.len > 0:
      # 模拟一个空行来触发最后的事件
      discard parser.processLine("")
      if parser.currentEvent.data.len > 0 or parser.currentEvent.id.len > 0:
        onEvent(parser.currentEvent)
  except Exception as e:
    if onError != nil:
      onError(e)
    else:
      raise e

## 流式响应读取器（用于 SSE 场景）
## 先读取响应头，然后持续读取 body 并解析 SSE
proc readSseResponse*(conn: Connection, onEvent: proc(ev: SseEvent),
                      onError: proc(e: ref Exception) = nil) =
  # 先读取状态行和头（复用 http11 的逻辑）
  let statusLine = conn.recvLine()
  if statusLine.len == 0:
    if onError != nil:
      onError(newException(SseError, "empty SSE response"))
    return

  # 简单解析状态行：跳过 "HTTP/1.1 " 前缀，读取状态码
  var idx = statusLine.find(' ')
  if idx >= 0:
    idx = statusLine.find(' ', idx + 1)

  # 读取头直到空行
  while true:
    let line = conn.recvLine()
    if line.len == 0 or line == "\r\n" or line == "":
      break

  # 开始读取 SSE body
  readSse(conn, onEvent, onError)
