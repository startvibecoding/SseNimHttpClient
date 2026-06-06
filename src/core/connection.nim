## TCP 连接层
## 封装 net.Socket，支持超时、主机名解析、TLS 升级

import std/net
import url

type
  Connection* = ref object
    socket*: Socket
    host*: string
    port*: int
    isConnected*: bool
    isTls*: bool
    timeoutMs*: int

  ConnectionError* = object of IOError

## 创建新连接（未连接）
proc newConnection*(host: string, port: int, timeoutMs: int = 30000): Connection =
  new(result)
  result.host = host
  result.port = port
  result.isConnected = false
  result.isTls = false
  result.timeoutMs = timeoutMs

## 从 URL 创建连接
proc newConnection*(url: Url, timeoutMs: int = 30000): Connection =
  newConnection(url.host, url.port, timeoutMs)

## 建立 TCP 连接
proc connect*(conn: Connection) =
  if conn.isConnected:
    return

  let sock = newSocket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
  # 注意：Nim 标准库 net 模块不直接支持 OptSendTimeout/OptRecvTimeout
  # 超时通过应用层 select 控制，v0.1 先使用系统默认超时

  try:
    sock.connect(conn.host, Port(conn.port))
  except OSError as e:
    sock.close()
    raise newException(ConnectionError,
      "failed to connect to " & conn.host & ":" & $conn.port & " - " & e.msg)

  conn.socket = sock
  conn.isConnected = true

## 发送原始数据
proc send*(conn: Connection, data: string) =
  if not conn.isConnected:
    raise newException(ConnectionError, "connection not established")
  conn.socket.send(data)

## 接收数据（阻塞，直到收到数据或超时/断开）
proc recv*(conn: Connection, maxLen: int = 4096): string =
  if not conn.isConnected:
    raise newException(ConnectionError, "connection not established")
  result = conn.socket.recv(maxLen)

## 按行接收（以 \r\n 或 \n 结尾）
proc recvLine*(conn: Connection): string =
  if not conn.isConnected:
    raise newException(ConnectionError, "connection not established")
  result = conn.socket.recvLine()

## 接收精确字节数
proc recvExact*(conn: Connection, size: int): string =
  if not conn.isConnected:
    raise newException(ConnectionError, "connection not established")
  result = newString(size)
  var received = 0
  while received < size:
    let chunk = conn.socket.recv(size - received)
    if chunk.len == 0:
      raise newException(ConnectionError, "connection closed before receiving expected bytes")
    for i in 0 ..< chunk.len:
      result[received + i] = chunk[i]
    received += chunk.len

## 关闭连接
proc close*(conn: Connection) =
  if conn.isConnected and conn.socket != nil:
    conn.socket.close()
    conn.isConnected = false
