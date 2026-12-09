"""Minimal write tool."""

from std.python import Python


struct WriteTool:
    def __init__(out self):
        pass

    def name(self) -> String:
        return "write"

    def description(self) -> String:
        return "Write content to a file, creating parent directories if needed. Parameters: path, content. Overwrites existing files."

    def parameters_json_schema(self) -> String:
        return (
            "{"
            + "\"type\":\"object\","
            + "\"properties\":{"
            +   "\"path\":{\"type\":\"string\"},"
            +   "\"content\":{\"type\":\"string\"}"
            + "},"
            + "\"required\":[\"path\",\"content\"]"
            + "}"
        )


def execute_write(path: String, content: String) raises -> String:
    var py_os = Python.import_module("os")
    var py_builtins = Python.import_module("builtins")

    var clean_path = path
    if clean_path.byte_length() > 0 and clean_path.as_bytes()[0] == UInt8(ord("@")):
        clean_path = String(clean_path[byte=1:])

    var cwd = String(py_os.getcwd())
    var abs_path: String
    if Bool(py=py_os.path.isabs(clean_path)):
        abs_path = clean_path
    else:
        abs_path = String(py_os.path.join(cwd, clean_path))
    var parent = String(py_os.path.dirname(abs_path))
    if parent.byte_length() > 0:
        py_os.makedirs(parent, exist_ok=True)

    var f = py_builtins.open(abs_path, "w", encoding="utf-8")
    f.write(content)
    f.close()
    return "Wrote " + String(content.byte_length()) + " bytes to " + clean_path
