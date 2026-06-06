import std/[json, os, strutils]
import sse_nim_http_client

## Anthropic Messages API SSE 流式示例
## 环境变量: ANTHROPIC_API_KEY

const
  AnthropicEndpoint = "https://api.anthropic.com/v1/messages"
  Model = "claude-sonnet-4-20250514"

proc main() =
  let apiKey = getEnv("ANTHROPIC_API_KEY", "")
  if apiKey == "":
    echo "Error: ANTHROPIC_API_KEY environment variable not set"
    quit(1)

  let requestBody = %*{
    "model": Model,
    "messages": [
      {"role": "user", "content": "Say hello in one sentence."}
    ],
    "max_tokens": 1024,
    "stream": true
  }

  var fullText = ""

  proc onEvent(ev: SseEvent) =
    let data = ev.data.strip()
    if data == "":
      return
    try:
      let event = parseJson(data)
      let eventType = event{"type"}.getStr("")
      case eventType
      of "content_block_delta":
        let delta = event{"delta"}
        let deltaType = delta{"type"}.getStr("")
        if deltaType == "text_delta":
          let text = delta{"text"}.getStr("")
          if text.len > 0:
            fullText.add(text)
            stdout.write(text)
            stdout.flushFile()
      of "message_stop":
        echo "\n\n[SSE stream finished]"
      of "error":
        let errMsg = event{"error"}{"message"}.getStr("unknown error")
        echo "\n[API Error: ", errMsg, "]"
      else:
        discard
    except JsonParsingError:
      discard

  proc onError(e: ref Exception) =
    echo "\n[SSE Error: ", e.msg, "]"

  echo "Sending request to Anthropic (", Model, ")..."
  echo "--- Response ---"

  client(AnthropicEndpoint)
    .header("x-api-key", apiKey)
    .header("anthropic-version", "2023-06-01")
    .header("content-type", "application/json")
    .ssePost($requestBody, "application/json", onEvent, onError)

  echo ""
  echo "\nFull response length: ", fullText.len, " chars"

main()
