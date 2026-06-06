import std/[unittest]
import ../src/streaming/sse

suite "SSE Parser":
  test "parse single event":
    let parser = newSseParser()
    let events = parser.feed("data: hello\n\n")
    check events.len == 1
    check events[0].event == "message"
    check events[0].data == "hello"

  test "parse event with type":
    let parser = newSseParser()
    let events = parser.feed("event: user\ndata: john\n\n")
    check events.len == 1
    check events[0].event == "user"
    check events[0].data == "john"

  test "parse multi-line data":
    let parser = newSseParser()
    let events = parser.feed("data: line1\ndata: line2\n\n")
    check events.len == 1
    check events[0].data == "line1\nline2"

  test "parse event with id and retry":
    let parser = newSseParser()
    let events = parser.feed("id: 123\nretry: 5000\ndata: msg\n\n")
    check events.len == 1
    check events[0].id == "123"
    check events[0].retry == 5000

  test "parse multiple events":
    let parser = newSseParser()
    let events = parser.feed("data: first\n\ndata: second\n\n")
    check events.len == 2
    check events[0].data == "first"
    check events[1].data == "second"

  test "ignore comments":
    let parser = newSseParser()
    let events = parser.feed(": this is a comment\ndata: real\n\n")
    check events.len == 1
    check events[0].data == "real"

  test "parse CRLF line endings":
    let parser = newSseParser()
    let events = parser.feed("data: hello\r\n\r\n")
    check events.len == 1
    check events[0].data == "hello"
