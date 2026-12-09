"""Minimal ANSI style helpers for terminal output."""

def ansi_reset() -> String:
    return "\x1b[0m"


def ansi_dim() -> String:
    return "\x1b[2m"


def ansi_bold() -> String:
    return "\x1b[1m"


def ansi_blue() -> String:
    return "\x1b[34m"


def ansi_cyan() -> String:
    return "\x1b[36m"


def ansi_green() -> String:
    return "\x1b[32m"


def ansi_yellow() -> String:
    return "\x1b[33m"


def ansi_magenta() -> String:
    return "\x1b[35m"


def style(text: String, color: String = "", bold: Bool = False, dim: Bool = False) -> String:
    var prefix = String()
    if bold:
        prefix += ansi_bold()
    if dim:
        prefix += ansi_dim()
    prefix += color
    return prefix + text + ansi_reset()
