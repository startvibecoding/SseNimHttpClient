import ../src/sse_nim_http_client

## SSE 流式监听示例

proc onEvent(ev: SseEvent) =
  echo "=== Event ==="
  echo "  type:  ", ev.event
  echo "  data:  ", ev.data
  echo "  id:    ", ev.id
  if ev.retry >= 0:
    echo "  retry: ", ev.retry

echo "Listening to SSE stream..."

client("http://localhost:8080/events")
  .header("accept", "text/event-stream")
  .sse(onEvent)
