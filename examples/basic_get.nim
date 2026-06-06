import ../src/sse_nim_http_client

## 基本 GET 请求示例

let res = client("http://httpbin.org/get").get()

res
  .then(proc (r: Response) =
    echo "Status: ", r.status
    echo "Body:"
    echo r.text
  )
  .catch(proc (e: ref Exception) =
    echo "Error: ", e.msg
  )

## 或者简洁写法
echo client("http://httpbin.org/get").get().response.text
