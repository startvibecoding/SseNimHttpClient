## TLS/SSL 封装
## 使用 Nim 标准库 net 模块的 newContext + wrapSocket 实现 TLS
## 默认严格证书验证，提供 insecureSkipVerify 开关

import std/net
import ../core/connection

type
  TlsConfig* = object
    insecureSkipVerify*: bool  ## 是否跳过证书验证（仅开发调试使用）
    caFile*: string            ## CA 证书路径（可选）
    certFile*: string          ## 客户端证书路径（可选）
    keyFile*: string           ## 客户端私钥路径（可选）

  TlsError* = object of IOError

## 默认 TLS 配置（严格验证）
proc defaultTlsConfig*(): TlsConfig =
  result.insecureSkipVerify = false
  result.caFile = ""
  result.certFile = ""
  result.keyFile = ""

## 开发调试用配置（跳过验证）
proc insecureTlsConfig*(): TlsConfig =
  result.insecureSkipVerify = true
  result.caFile = ""
  result.certFile = ""
  result.keyFile = ""

## 创建 net.SslContext（使用 Nim 标准库封装）
proc createNetSslContext*(config: TlsConfig): net.SslContext =
  let verifyMode =
    if config.insecureSkipVerify:
      net.CVerifyNone
    else:
      net.CVerifyPeerUseEnvVars  # 验证 + 使用环境变量查找证书

  try:
    result = net.newContext(
      protVersion = net.protSSLv23,
      verifyMode = verifyMode,
      certFile = config.certFile,
      keyFile = config.keyFile,
      caFile = config.caFile
    )
  except Exception as e:
    raise newException(TlsError, "failed to create SSL context: " & e.msg)

## 将已有 TCP 连接升级为 TLS（客户端模式）
proc startTls*(conn: Connection, config: TlsConfig = defaultTlsConfig()) =
  if conn.isTls:
    return
  if not conn.isConnected:
    raise newException(TlsError, "cannot start TLS on unconnected socket")

  let ctx = createNetSslContext(config)
  try:
    # 使用 wrapConnectedSocket 执行完整的客户端握手（含 SNI）
    net.wrapConnectedSocket(ctx, conn.socket, net.handshakeAsClient, conn.host)
    conn.isTls = true
  except Exception as e:
    raise newException(TlsError, "TLS handshake failed for " & conn.host & ": " & e.msg)

## 简化 HTTPS 连接：直接连接 + TLS
proc connectHttps*(host: string, port: int = 443,
                   config: TlsConfig = defaultTlsConfig(),
                   timeoutMs: int = 30000): Connection =
  result = newConnection(host, port, timeoutMs)
  result.connect()
  result.startTls(config)
