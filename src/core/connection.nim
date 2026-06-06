## TCP 连接层
## 封装 net.Socket，支持超时、主机名解析、TLS 升级

import std/[net, nativesockets, strutils]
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

## 内部：等待 socket 可读（带超时）
proc waitReadable*(conn: Connection) =
  if conn.timeoutMs <= 0: return
  if conn.socket.hasDataBuffered(): return
  var readFds: seq[SocketHandle] = @[conn.socket.getFd()]
  let ready = nativesockets.selectRead(readFds, conn.timeoutMs)
  if ready <= 0:
    raise newException(ConnectionError,
      "recv timeout after " & $conn.timeoutMs & "ms from " & conn.host)

## 内部：等待 socket 可写（带超时）
proc waitWritable*(sock: Socket, timeoutMs: int, host: string) =
  if timeoutMs <= 0: return
  var writeFds: seq[SocketHandle] = @[sock.getFd()]
  let ready = nativesockets.selectWrite(writeFds, timeoutMs)
  if ready <= 0:
    raise newException(ConnectionError,
      "connect/send timeout after " & $timeoutMs & "ms to " & host)

## 建立 TCP 连接（支持连接超时）
proc connect*(conn: Connection) =
  if conn.isConnected:
    return

  let sock = newSocket(AF_INET, SOCK_STREAM, IPPROTO_TCP)

  try:
    if conn.timeoutMs > 0:
      # 非阻塞 connect + select 实现超时
      sock.getFd().setBlocking(false)
      var connectErr: ref Exception = nil
      try:
        sock.connect(conn.host, Port(conn.port))
      except OSError as e:
        # 非阻塞 socket connect 返回 EINPROGRESS / EAGAIN / WSAEWOULDBLOCK 是正常行为
        # 通过异常消息判断，避免 osLastError() 状态不可靠的问题
        let msg = e.msg.toLowerAscii()
        if msg.find("in progress") < 0 and msg.find("would block") < 0 and
           msg.find("already") < 0:
          connectErr = getCurrentException()
      if connectErr != nil:
        raise connectErr

      # select 等待可写
      waitWritable(sock, conn.timeoutMs, conn.host)

      sock.getFd().setBlocking(true)
    else:
      sock.connect(conn.host, Port(conn.port))
  except Exception as e:
    sock.close()
    raise newException(ConnectionError,
      "failed to connect to " & conn.host & ":" & $conn.port & " - " & e.msg)

  conn.socket = sock
  conn.isConnected = true

## 发送原始数据（支持发送超时）
proc send*(conn: Connection, data: string) =
  if not conn.isConnected:
    raise newException(ConnectionError, "connection not established")
  if conn.timeoutMs > 0:
    waitWritable(conn.socket, conn.timeoutMs, conn.host)
  conn.socket.send(data)

## 接收数据（带超时）
proc recv*(conn: Connection, maxLen: int = 4096): string =
  if not conn.isConnected:
    raise newException(ConnectionError, "connection not established")
  conn.waitReadable()
  result = conn.socket.recv(maxLen)

## 按行接收（带超时）
proc recvLine*(conn: Connection): string =
  if not conn.isConnected:
    raise newException(ConnectionError, "connection not established")
  conn.waitReadable()
  result = conn.socket.recvLine()

## 接收精确字节数（带超时）
proc recvExact*(conn: Connection, size: int): string =
  if not conn.isConnected:
    raise newException(ConnectionError, "connection not established")
  result = newString(size)
  var received = 0
  while received < size:
    conn.waitReadable()
    let chunk = conn.socket.recv(size - received)
    if chunk.len == 0:
      raise newException(ConnectionError,
        "connection closed before receiving expected bytes")
    for i in 0 ..< chunk.len:
      result[received + i] = chunk[i]
    received += chunk.len

## 关闭连接
proc close*(conn: Connection) =
  if conn.isConnected and conn.socket != nil:
    conn.socket.close()
    conn.isConnected = false
