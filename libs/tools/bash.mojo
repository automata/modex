"""Minimal bash tool."""

from std.python import Python, PythonObject

comptime DEFAULT_MAX_BYTES = 50 * 1024
comptime DEFAULT_MAX_LINES = 2000


struct BashTool:
    def __init__(out self):
        pass

    def name(self) -> String:
        return "bash"

    def description(self) -> String:
        return "Execute a shell command in the current working directory. Parameters: command, timeout (optional seconds). Output is truncated to 2000 lines or 50KB."

    def parameters_json_schema(self) -> String:
        return (
            "{"
            + "\"type\":\"object\","
            + "\"properties\":{"
            +   "\"command\":{\"type\":\"string\"},"
            +   "\"timeout\":{\"type\":\"integer\"}"
            + "},"
            + "\"required\":[\"command\"]"
            + "}"
        )


def execute_bash(command: String, timeout: Int = 0) raises -> String:
    var subprocess = Python.import_module("subprocess")
    try:
        var result: PythonObject
        if timeout > 0:
            result = subprocess.run(
                command,
                shell=True,
                text=True,
                capture_output=True,
                timeout=timeout,
            )
        else:
            result = subprocess.run(
                command,
                shell=True,
                text=True,
                capture_output=True,
            )
        var output = String(result.stdout) + String(result.stderr)
        output = _truncate(output)
        return output + "\n\n[exit code: " + String(Int(py=result.returncode)) + "]"
    except e:
        return "Error executing bash command: " + String(e)


def _truncate(s: String) -> String:
    var out = s
    var truncated = False
    if out.byte_length() > DEFAULT_MAX_BYTES:
        out = String(out[byte=:DEFAULT_MAX_BYTES])
        truncated = True
    var lines = 0
    for i in range(out.byte_length()):
        if out.as_bytes()[i] == UInt8(ord("\n")):
            lines += 1
            if lines >= DEFAULT_MAX_LINES:
                out = String(out[byte=:i])
                truncated = True
                break
    if truncated:
        out += "\n[Output truncated]"
    return out
