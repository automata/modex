"""OpenRouter streaming client.

Uses Python `requests` for HTTP compatibility with the installed Mojo nightly,
while preserving streamed response/tool-call handling for the app-level loop.
"""

from std.collections import List
from std.os import getenv
from std.python import Python

from .history import SessionHistory, SessionMessage
from .types import OpenRouterChunk, OpenRouterToolCall, OpenRouterToolSpec


def _json_quote(s: String) -> String:
    var out = "\""
    var bytes = s.as_bytes()
    for i in range(s.byte_length()):
        var b = bytes[i]
        if b == UInt8(ord("\"")):
            out += "\\\""
        elif b == UInt8(ord("\\")):
            out += "\\\\"
        elif b == UInt8(ord("\n")):
            out += "\\n"
        elif b == UInt8(ord("\r")):
            out += "\\r"
        elif b == UInt8(ord("\t")):
            out += "\\t"
        else:
            out += chr(Int(b))
    out += "\""
    return out


def _tool_call_to_json(call: OpenRouterToolCall) -> String:
    return (
        "{\"id\":" + _json_quote(call.id)
        + ",\"type\":\"function\",\"function\":{\"name\":" + _json_quote(call.function_name)
        + ",\"arguments\":" + _json_quote(call.arguments)
        + "}}"
    )


def _message_to_json(msg: SessionMessage) -> String:
    var out = "{\"role\":" + _json_quote(msg.role)
    if msg.role == "assistant":
        out += ",\"content\":" + _json_quote(msg.content)
        if len(msg.tool_calls) > 0:
            out += ",\"tool_calls\":["
            for i in range(len(msg.tool_calls)):
                if i > 0:
                    out += ","
                out += _tool_call_to_json(msg.tool_calls[i])
            out += "]"
    elif msg.role == "tool":
        out += ",\"tool_call_id\":" + _json_quote(msg.tool_call_id)
        out += ",\"content\":" + _json_quote(msg.content)
    else:
        out += ",\"content\":" + _json_quote(msg.content)
    out += "}"
    return out


def _history_to_messages_json(history: SessionHistory) -> String:
    var out = "["
    for i in range(len(history.messages)):
        if i > 0:
            out += ","
        out += _message_to_json(history.messages[i])
    out += "]"
    return out


def _tools_to_json(tools: List[OpenRouterToolSpec]) -> String:
    var out = "["
    for i in range(len(tools)):
        if i > 0:
            out += ","
        var tool = tools[i].copy()
        out += (
            "{\"type\":\"function\",\"function\":{\"name\":" + _json_quote(tool.name)
            + ",\"description\":" + _json_quote(tool.description)
            + ",\"parameters\":" + tool.parameters_json_schema
            + "}}"
        )
    out += "]"
    return out


def _build_payload_json(model: String, history: SessionHistory, tools: List[OpenRouterToolSpec]) -> String:
    var out = "{\"model\":" + _json_quote(model)
    out += ",\"messages\":" + _history_to_messages_json(history)
    out += ",\"stream\":true"
    if len(tools) > 0:
        out += ",\"tools\":" + _tools_to_json(tools)
    out += "}"
    return out


def _print_stream_chunk(chunk: OpenRouterChunk):
    if chunk.delta.byte_length() > 0:
        print(chunk.delta, end="")
        return

    if chunk.has_tool_call():
        if chunk.tool_call_name.byte_length() > 0:
            print("\n[tool] " + chunk.tool_call_name, end="")
            if chunk.tool_call_arguments.byte_length() > 0:
                print(" " + chunk.tool_call_arguments, end="")
        elif chunk.tool_call_arguments.byte_length() > 0:
            print(chunk.tool_call_arguments, end="")
        return

    if chunk.finish_reason == "tool_calls":
        print()


def _assemble_tool_calls(chunks: List[OpenRouterChunk]) -> List[OpenRouterToolCall]:
    var calls = List[OpenRouterToolCall]()

    for chunk in chunks:
        if not chunk.has_tool_call():
            continue

        var found = False
        for i in range(len(calls)):
            if calls[i].index == chunk.tool_call_index:
                found = True
                if chunk.tool_call_id.byte_length() > 0:
                    calls[i].id = chunk.tool_call_id
                if chunk.tool_call_name.byte_length() > 0:
                    calls[i].function_name = chunk.tool_call_name
                calls[i].arguments += chunk.tool_call_arguments
                break

        if not found:
            calls.append(
                OpenRouterToolCall(
                    chunk.tool_call_index,
                    chunk.tool_call_id,
                    chunk.tool_call_name,
                    chunk.tool_call_arguments,
                )
            )

    return calls^


def _assistant_message_from_chunks(chunks: List[OpenRouterChunk]) -> SessionMessage:
    var content = String()
    for chunk in chunks:
        if chunk.delta.byte_length() > 0:
            content += chunk.delta

    var tool_calls = _assemble_tool_calls(chunks)
    if len(tool_calls) > 0:
        return SessionMessage("assistant", content, "", tool_calls)
    return SessionMessage("assistant", content)


struct OpenRouter:
    """Minimal OpenRouter client using OpenAI-compatible chat completions."""

    var api_key: String
    var base_url: String
    var referer: String
    var title: String

    def __init__(
        out self,
        api_key: String,
        base_url: String = "https://openrouter.ai/api/v1",
        referer: String = "https://github.com/automata/modex",
        title: String = "modex",
    ):
        self.api_key = api_key
        self.base_url = base_url
        self.referer = referer
        self.title = title

    @staticmethod
    def from_env() raises -> Self:
        var key = getenv("OPENROUTER_API_KEY")
        if key.byte_length() == 0:
            raise Error("OPENROUTER_API_KEY is not set")
        return Self(key)

    def create(
        self,
        model: String,
        history: SessionHistory,
        tools: List[OpenRouterToolSpec] = List[OpenRouterToolSpec](),
    ) raises -> SessionMessage:
        """Create one streamed assistant turn from existing session history."""
        var requests = Python.import_module("requests")
        var json = Python.import_module("json")
        var builtins = Python.import_module("builtins")
        var none_to_empty_string = Python.evaluate("lambda x: '' if x is None else x")
        var none_to_empty_list = Python.evaluate("lambda x: [] if x is None else x")
        var none_to_empty_dict = Python.evaluate("lambda x: {} if x is None else x")

        var url = self.base_url + "/chat/completions"
        var payload_json = _build_payload_json(model, history, tools)
        var headers_json = (
            "{\"Authorization\":\"Bearer " + self.api_key
            + "\",\"Content-Type\":\"application/json\",\"Accept\":\"text/event-stream\",\"HTTP-Referer\":" + _json_quote(self.referer)
            + ",\"X-Title\":" + _json_quote(self.title)
            + "}"
        )
        var headers = json.loads(headers_json)
        var response = requests.post(url, headers=headers, data=payload_json, stream=True)
        if Int(py=response.status_code) < 200 or Int(py=response.status_code) >= 300:
            raise Error("OpenRouter returned HTTP " + String(response.status_code) + ": " + String(response.text))

        var chunks = List[OpenRouterChunk]()
        for line_obj in response.iter_lines(decode_unicode=True):
            var line = String(line_obj)
            if line.byte_length() == 0:
                continue
            if not line.startswith("data:"):
                continue

            var data = String(String(line[byte=5:]).strip())
            if data.byte_length() == 0 or data == "[DONE]":
                continue

            var obj = json.loads(data)
            var choices = none_to_empty_list(obj.get("choices"))
            if Int(py=builtins.len(choices)) == 0:
                continue

            var choice = choices[0]
            var delta_obj = none_to_empty_dict(choice.get("delta"))
            var finish_reason = String(none_to_empty_string(choice.get("finish_reason")))
            var text_delta = String(none_to_empty_string(delta_obj.get("content")))

            if text_delta.byte_length() > 0 or finish_reason.byte_length() > 0:
                var text_chunk = OpenRouterChunk(text_delta, finish_reason, data)
                _print_stream_chunk(text_chunk)
                chunks.append(text_chunk.copy())

            var tool_calls = none_to_empty_list(delta_obj.get("tool_calls"))
            for i in range(Int(py=builtins.len(tool_calls))):
                var tool_call = tool_calls[i]
                var index = Int(py=tool_call.get("index", i))
                var id = String(none_to_empty_string(tool_call.get("id")))
                var function_obj = none_to_empty_dict(tool_call.get("function"))
                var function_name = String(none_to_empty_string(function_obj.get("name")))
                var arguments = String(none_to_empty_string(function_obj.get("arguments")))

                var tool_chunk = OpenRouterChunk(
                    "",
                    finish_reason,
                    data,
                    index,
                    id,
                    function_name,
                    arguments,
                )
                _print_stream_chunk(tool_chunk)
                chunks.append(tool_chunk.copy())

        return _assistant_message_from_chunks(chunks)

    def stream_messages(
        self,
        model: String,
        user_messages: List[String],
        tools: List[OpenRouterToolSpec] = List[OpenRouterToolSpec](),
        system_prompt: String = "",
    ) raises:
        var history = SessionHistory()
        if system_prompt.byte_length() > 0:
            history.append_system(system_prompt)
        for message in user_messages:
            history.append_user(message)
        _ = self.create(model, history, tools)
