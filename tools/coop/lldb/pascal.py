"""LLDB summaries for Free Pascal strings in the port's debug build.

FPC's DWARF describes WideString/UnicodeString as `WIDECHAR *` and AnsiString as
`ANSICHAR *`, so LLDB shows only the address. These summaries show the text.
Loaded by tools/coop/lldb/init.lldb (`command script import`).
"""

import lldb

LIMIT = 512  # characters shown at most


def _read(process, address, size):
    error = lldb.SBError()
    data = process.ReadMemory(address, size, error)
    return data if error.Success() else None


def _length(process, address, offset, width, unit):
    """Length stored before the text; None if it is unreadable or implausible."""
    raw = _read(process, address - offset, width)
    if raw is None:
        return None
    length = int.from_bytes(raw, "little", signed=True) // unit
    return length if 0 <= length < 1 << 24 else None


def _text(valobj, unit, offset, width, encoding):
    address = valobj.GetValueAsUnsigned(0)
    if address == 0:
        return "''"
    process = valobj.GetProcess()
    # WideString is a Windows BSTR: a 32-bit byte count. AnsiString and
    # UnicodeString store a SizeInt character count.
    length = _length(process, address, offset, width, unit)
    if length is None:
        length = LIMIT
    raw = _read(process, address, min(length, LIMIT) * unit) or b""
    text = raw.decode(encoding, errors="replace")
    if length == LIMIT or "\0" in text:
        text = text.split("\0", 1)[0]
    suffix = "..." if length > LIMIT else ""
    return "'" + text.replace("'", "''") + "'" + suffix


def wide_string(valobj, _dict):
    return _text(valobj, 2, 4, 4, "utf-16-le")


def unicode_string(valobj, _dict):
    return _text(valobj, 2, 8, 8, "utf-16-le")


def ansi_string(valobj, _dict):
    # The game's AnsiStrings hold the Windows-1251 era texts or UTF-8 paths.
    return _text(valobj, 1, 8, 8, "utf-8")


def __lldb_init_module(debugger, _dict):
    for type_name, function in (
        ("WIDESTRING", "wide_string"),
        ("UNICODESTRING", "unicode_string"),
        ("ANSISTRING", "ansi_string"),
    ):
        debugger.HandleCommand(
            f"type summary add --skip-references -F {__name__}.{function} {type_name}"
        )
