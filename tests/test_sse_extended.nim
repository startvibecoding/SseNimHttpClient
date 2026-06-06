import std/[unittest]
import ../src/streaming/sse

suite "SSE Parser Edge Cases":
  test "empty feed returns no events":
    let parser = newSseParser()
    let events = parser.feed("")
    check events.len == 0

  test "single newline does not trigger event":
    let parser = newSseParser()
    let events = parser.feed("\n")
    check events.len == 0

  test "data without trailing newline is buffered":
    let parser = newSseParser()
    let events = parser.feed("data: hello")
    check events.len == 0
    let events2 = parser.feed("\n\n")
    check events2.len == 1
    check events2[0].data == "hello"

  test "event with empty data":
    let parser = newSseParser()
    let events = parser.feed("event: ping\n\n")
    check events.len == 0

  test "multiple data lines concatenated":
    let parser = newSseParser()
    let events = parser.feed("data: line1\ndata: line2\ndata: line3\n\n")
    check events.len == 1
    check events[0].data == "line1\nline2\nline3"

  test "retry field parsing":
    let parser = newSseParser()
    let events = parser.feed("retry: 3000\ndata: hello\n\n")
    check events.len == 1
    check events[0].retry == 3000

  test "invalid retry is ignored":
    let parser = newSseParser()
    let events = parser.feed("retry: notanumber\ndata: hello\n\n")
    check events.len == 1
    check events[0].retry == -1

  test "unknown fields are ignored":
    let parser = newSseParser()
    let events = parser.feed("unknown: value\ndata: hello\n\n")
    check events.len == 1
    check events[0].data == "hello"

  test "comment line is ignored":
    let parser = newSseParser()
    let events = parser.feed(":this is a comment\ndata: hello\n\n")
    check events.len == 1
    check events[0].data == "hello"

  test "event defaults to message":
    let parser = newSseParser()
    let events = parser.feed("data: hello\n\n")
    check events[0].event == "message"

  test "CRLF line endings":
    let parser = newSseParser()
    let events = parser.feed("data: hello\r\n\r\n")
    check events.len == 1
    check events[0].data == "hello"

  test "mixed line endings":
    let parser = newSseParser()
    let events = parser.feed("data: hello\r\ndata: world\n\n")
    check events.len == 1
    check events[0].data == "hello\nworld"

  test "partial CRLF split across feeds":
    let parser = newSseParser()
    let events1 = parser.feed("data: hello\r")
    check events1.len == 0
    let events2 = parser.feed("\ndata: world\r\n\r\n")
    check events2.len == 1
    check events2[0].data == "hello\nworld"

  test "id field preserved":
    let parser = newSseParser()
    let events = parser.feed("id: abc123\ndata: hello\n\n")
    check events.len == 1
    check events[0].id == "abc123"

  test "multiple events in single feed":
    let parser = newSseParser()
    let events = parser.feed("data: first\n\ndata: second\n\ndata: third\n\n")
    check events.len == 3
    check events[0].data == "first"
    check events[1].data == "second"
    check events[2].data == "third"

  test "empty data lines do not trigger event":
    let parser = newSseParser()
    let events = parser.feed("data: \n\n")
    check events.len == 0

  test "field with leading space in value":
    let parser = newSseParser()
    let events = parser.feed("data:  hello with space\n\n")
    check events.len == 1
    check events[0].data == " hello with space"

suite "SseEvent Object":
  test "default values":
    let ev = SseEvent()
    check ev.event == ""
    check ev.data == ""
    check ev.id == ""
    check ev.retry == 0
