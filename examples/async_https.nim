import std/asyncdispatch
import ../src/sse_nim_http_client

## 异步 HTTPS GET 示例

proc main() {.async.} =
  echo "Fetching via async HTTPS..."
  try:
    let res = await client("https://httpbin.org/get")
      .header("Accept", "application/json")
      .getAsync()

    echo "Status: ", res.status
    echo "Body length: ", res.text.len
    echo "First 200 chars:"
    echo res.text[0 ..< min(200, res.text.len)]
  except Exception as e:
    echo "Error: ", e.msg

waitFor main()
