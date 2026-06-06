import std/[json, os, strutils]
import sse_nim_http_client

## OpenAI Chat Completions SSE 流式示例
## 环境变量: OPENAI_API_KEY

const
  OpenAIEndpoint = "https://api.openai.com/v1/chat/completions"
  Model = "gpt-4o"

proc main() =
  let apiKey = getEnv("OPENAI_API_KEY", "")
  if apiKey == "":
    echo "Error: OPENAI_API_KEY environment variable not set"
    quit(1)

  let requestBody = %*{
    "model": Model,
    "messages": [
      {"role": "user", "content": "Say hello in one sentence."}
    ],
    "stream": true
  }

  var fullText = ""

  proc onEvent(ev: SseEvent) =
    let data = ev.data.strip()
    if data == "":
      return
    if data == "[DONE]":
      echo "\n\n[SSE stream finished]"
      return
    try:
      let chunk = parseJson(data)
      if chunk.hasKey("choices") and chunk["choices"].len > 0:
        let delta = chunk["choices"][0]{"delta"}
        if delta.hasKey("content"):
          let text = delta["content"].getStr("")
          if text.len > 0:
            fullText.add(text)
            stdout.write(text)
            stdout.flushFile()
    except JsonParsingError:
      discard

  proc onError(e: ref Exception) =
    echo "\n[SSE Error: ", e.msg, "]"

  echo "Sending request to OpenAI (", Model, ")..."
  echo "--- Response ---"

  client(OpenAIEndpoint)
    .header("authorization", "Bearer " & apiKey)
    .header("content-type", "application/json")
    .ssePost($requestBody, "application/json", onEvent, onError)

  echo ""
  echo "\nFull response length: ", fullText.len, " chars"

main()
