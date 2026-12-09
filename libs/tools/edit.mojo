"""Minimal edit tool using exact text replacement."""

from std.python import Python


struct EditTool:
    def __init__(out self):
        pass

    def name(self) -> String:
        return "edit"

    def description(self) -> String:
        return "Apply exact text replacements to a file. Parameters: path, edits[{oldText,newText}]. Each oldText should match uniquely."

    def parameters_json_schema(self) -> String:
        return (
            "{"
            + "\"type\":\"object\","
            + "\"properties\":{"
            +   "\"path\":{\"type\":\"string\"},"
            +   "\"edits\":{"
            +     "\"type\":\"array\","
            +     "\"items\":{"
            +       "\"type\":\"object\","
            +       "\"properties\":{"
            +         "\"oldText\":{\"type\":\"string\"},"
            +         "\"newText\":{\"type\":\"string\"}"
            +       "},"
            +       "\"required\":[\"oldText\",\"newText\"]"
            +     "}"
            +   "}"
            + "},"
            + "\"required\":[\"path\",\"edits\"]"
            + "}"
        )


def execute_edit(path: String, edits_json: String) raises -> String:
    var py_os = Python.import_module("os")
    var py_builtins = Python.import_module("builtins")
    var json = Python.import_module("json")

    var clean_path = path
    if clean_path.byte_length() > 0 and clean_path.as_bytes()[0] == UInt8(ord("@")):
        clean_path = String(clean_path[byte=1:])

    var cwd = String(py_os.getcwd())
    var abs_path: String
    if Bool(py=py_os.path.isabs(clean_path)):
        abs_path = clean_path
    else:
        abs_path = String(py_os.path.join(cwd, clean_path))
    var content = String(py_builtins.open(abs_path, "r", encoding="utf-8", errors="replace").read())

    var edits = json.loads(edits_json)
    var builtins = Python.import_module("builtins")
    var edit_count = Int(py=builtins.len(edits))
    for i in range(edit_count):
        var edit = edits[i]
        var old_text = String(edit.get("oldText", ""))
        var new_text = String(edit.get("newText", ""))
        var occurrences = Int(py=content.count(old_text))
        if occurrences != 1:
            return "Error: oldText must match exactly once for edit " + String(i) + ", found " + String(occurrences)
        content = String(content.replace(old_text, new_text))

    var f = py_builtins.open(abs_path, "w", encoding="utf-8")
    f.write(content)
    f.close()
    return "Applied " + String(edit_count) + " edits to " + clean_path
