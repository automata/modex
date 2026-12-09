from std.collections import List
from llm import OpenRouter, OpenRouterToolSpec, SessionHistory
from std.os import getenv
from std.python import Python
from style import ansi_cyan, ansi_green, ansi_yellow, style
from tools import builtin_tool_definitions, execute_builtin_tool


def system_prompt() -> String:
    return (
        "You are modex, a minimal AI coding agent running in a local repository. "
        "Be concise, practical, and action-oriented. "
        "Use the available tools when needed to inspect files, edit code, write files, or run shell commands. "
        "Prefer reading files before changing them. "
        "Do not invent file contents you have not inspected when inspection is important. "
        "When using edit, make precise replacements. "
        "When using bash, keep commands focused and relevant. "
        "After using tools, summarize what you changed or found clearly."
    )


def _print_banner(model: String):
    print(style("modex 🔥", ansi_green(), bold=True), end="\n\n")
    print(style("Model:", ansi_cyan(), bold=True), model)
    print(style("Tools:", ansi_cyan(), bold=True), "read, write, edit, bash")
    print(style("Commands:", ansi_cyan(), bold=True), "/exit, /quit")


def _read_prompt() raises -> String:
    var sys = Python.import_module("sys")
    var line = String(sys.stdin.readline())
    if line.byte_length() == 0:
        raise Error("stdin closed")
    return String(line.rstrip("\n"))


def _default_tool_schemas() -> List[OpenRouterToolSpec]:
    var specs = List[OpenRouterToolSpec]()
    for tool in builtin_tool_definitions():
        specs.append(OpenRouterToolSpec(tool.name, tool.description, tool.parameters_json_schema))
    return specs^


def _execute_tool_call(name: String, arguments: String) -> String:
    try:
        return execute_builtin_tool(name, arguments)
    except e:
        return "Error executing tool '" + name + "': " + String(e)


def _run_turn_loop(
    client: OpenRouter,
    model: String,
    prompt: String,
    max_turns: Int = 6,
) raises -> String:
    var history = SessionHistory()
    history.append_system(system_prompt())
    history.append_user(prompt)

    var tools = _default_tool_schemas()

    for _turn in range(max_turns):
        var message = client.create(model, history, tools)

        if len(message.tool_calls) == 0:
            history.append_message(message)
            return message.content

        history.append_message(message)

        for call in message.tool_calls:
            var tool_result = _execute_tool_call(call.function_name, call.arguments)
            history.append_tool_result(call.id, tool_result)

    raise Error("tool loop exceeded max_turns without a final response")


def main() raises:
    var model = getenv("OPENROUTER_MODEL")
    if model.byte_length() == 0:
        model = "openai/gpt-4o-mini"

    _print_banner(model)

    var client: OpenRouter
    try:
        client = OpenRouter.from_env()
    except e:
        print(style("OPENROUTER_API_KEY is not set. Set it before chatting.", ansi_yellow(), bold=True))
        return

    while True:
        print(style("\n\n> ", ansi_green(), bold=True), end="")

        var prompt: String
        try:
            prompt = _read_prompt()
        except e:
            print()
            print(style("bye", dim=True))
            break

        if prompt.byte_length() == 0:
            continue
        if prompt == "/exit" or prompt == "/quit":
            print(style("bye", dim=True))
            break

        print()
        _ = _run_turn_loop(client, model, prompt)
