import ../src/sse_nim_http_client

## POST JSON 请求示例

let res = client("http://httpbin.org/post")
  .header("X-Custom-Header", "nim-client")
  .post("""{"name":"nim","type":"http"}""", "application/json")

res.then(proc (r: Response) =
  echo "Status: ", r.status
  echo "Response:"
  echo r.text
)
