# -*- coding: utf-8 -*-
"""Create or update a Windows desktop shortcut (.lnk) using pure ctypes COM.

No third-party packages required. All paths are supplied by the caller, so this
script contains no machine-specific absolute paths.
"""
import argparse
import ctypes
import os
import struct
from ctypes import wintypes


def guid(text):
    a, b, c, d, e = text.split("-")
    return struct.pack("<IHH", int(a, 16), int(b, 16), int(c, 16)) + bytes.fromhex(d + e)


CLSID_SHELL_LINK = guid("00021401-0000-0000-C000-000000000046")
IID_ISHELL_LINK_W = guid("000214F9-0000-0000-C000-000000000046")
IID_IPERSIST_FILE = guid("0000010B-0000-0000-C000-000000000046")

ole32 = ctypes.windll.ole32
ole32.CoInitialize.argtypes = [ctypes.c_void_p]
ole32.CoInitialize.restype = ctypes.c_long
ole32.CoCreateInstance.argtypes = [ctypes.c_void_p, ctypes.c_void_p, wintypes.DWORD,
                                   ctypes.c_void_p, ctypes.POINTER(ctypes.c_void_p)]
ole32.CoCreateInstance.restype = ctypes.c_long
ole32.CoUninitialize.argtypes = []
ole32.CoUninitialize.restype = None


def pvoid(raw):
    return ctypes.cast(ctypes.create_string_buffer(raw), ctypes.c_void_p)


def call(self_ptr, index, restype, argtypes, *args):
    vtable = ctypes.cast(ctypes.c_void_p(self_ptr), ctypes.POINTER(ctypes.c_void_p))[0]
    fn_ptr = ctypes.cast(ctypes.c_void_p(vtable), ctypes.POINTER(ctypes.c_void_p))[index]
    fn = ctypes.WINFUNCTYPE(restype, ctypes.c_void_p, *argtypes)(fn_ptr)
    return fn(ctypes.c_void_p(self_ptr), *args)


def default_desktop():
    """Resolve the real Desktop path via SHGetFolderPath (CSIDL_DESKTOPDIRECTORY)."""
    try:
        buf = ctypes.create_unicode_buffer(1024)
        shell32 = ctypes.windll.shell32
        shell32.SHGetFolderPathW.argtypes = [wintypes.HWND, ctypes.c_int, wintypes.HANDLE,
                                             wintypes.DWORD, ctypes.c_wchar_p]
        shell32.SHGetFolderPathW.restype = ctypes.c_long
        hr = shell32.SHGetFolderPathW(None, 0x0010, None, 0, buf)  # CSIDL_DESKTOPDIRECTORY
        if hr == 0 and os.path.isdir(buf.value):
            return buf.value
    except Exception:
        pass
    return os.path.join(os.path.expanduser("~"), "Desktop")


def create_shortcut(lnk_path, target, arguments="", icon=None, working_dir=None, description=""):
    """Create one shortcut. Raises RuntimeError with HRESULT on COM failure."""
    ole32.CoInitialize(None)
    link = ctypes.c_void_p()
    hr = ole32.CoCreateInstance(pvoid(CLSID_SHELL_LINK), None, 1,
                                pvoid(IID_ISHELL_LINK_W), ctypes.byref(link))
    if hr:
        ole32.CoUninitialize()
        raise RuntimeError("CoCreateInstance failed: 0x%08X" % (hr & 0xFFFFFFFF))
    try:
        call(link.value, 20, ctypes.c_long, [ctypes.c_wchar_p], target)  # SetPath
        if arguments:
            call(link.value, 11, ctypes.c_long, [ctypes.c_wchar_p], arguments)  # SetArguments
        if working_dir:
            call(link.value, 9, ctypes.c_long, [ctypes.c_wchar_p], working_dir)  # SetWorkingDirectory
        if icon:
            icon_path, _, idx = icon.partition(",")
            icon_index = int(idx) if idx.strip().lstrip("-").isdigit() else 0
            call(link.value, 17, ctypes.c_long, [ctypes.c_wchar_p, ctypes.c_int],
                 icon_path, icon_index)  # SetIconLocation
        if description:
            call(link.value, 7, ctypes.c_long, [ctypes.c_wchar_p], description)  # SetDescription

        persist = ctypes.c_void_p()
        hr = call(link.value, 0, ctypes.c_long,
                  [ctypes.c_void_p, ctypes.POINTER(ctypes.c_void_p)],
                  pvoid(IID_IPERSIST_FILE), ctypes.byref(persist))  # QueryInterface
        if hr:
            raise RuntimeError("QueryInterface(IPersistFile) failed: 0x%08X" % (hr & 0xFFFFFFFF))
        hr = call(persist.value, 6, ctypes.c_long, [ctypes.c_wchar_p, wintypes.BOOL], lnk_path, 1)  # Save
        if hr:
            raise RuntimeError("Save failed: 0x%08X" % (hr & 0xFFFFFFFF))
    finally:
        call(link.value, 2, wintypes.ULONG, [])  # Release
        ole32.CoUninitialize()
    return lnk_path


def read_shortcut(lnk_path):
    """Read back target/arguments/icon of a shortcut for verification."""
    ole32.CoInitialize(None)
    link = ctypes.c_void_p()
    hr = ole32.CoCreateInstance(pvoid(CLSID_SHELL_LINK), None, 1,
                                pvoid(IID_ISHELL_LINK_W), ctypes.byref(link))
    if hr:
        ole32.CoUninitialize()
        raise RuntimeError("CoCreateInstance failed: 0x%08X" % (hr & 0xFFFFFFFF))
    try:
        persist = ctypes.c_void_p()
        call(link.value, 0, ctypes.c_long, [ctypes.c_void_p, ctypes.POINTER(ctypes.c_void_p)],
             pvoid(IID_IPERSIST_FILE), ctypes.byref(persist))
        call(persist.value, 5, ctypes.c_long, [ctypes.c_wchar_p, wintypes.DWORD], lnk_path, 0)  # Load

        target_buf = ctypes.create_unicode_buffer(2048)
        call(link.value, 3, ctypes.c_long,
             [ctypes.c_wchar_p, wintypes.DWORD, ctypes.POINTER(ctypes.c_wchar_p), wintypes.DWORD],
             target_buf, 2048, None, 0)  # GetPath
        args_buf = ctypes.create_unicode_buffer(2048)
        call(link.value, 10, ctypes.c_long, [ctypes.c_wchar_p, wintypes.DWORD], args_buf, 2048)  # GetArguments
        icon_buf = ctypes.create_unicode_buffer(2048)
        icon_idx = wintypes.INT()
        call(link.value, 16, ctypes.c_long,
             [ctypes.c_wchar_p, wintypes.DWORD, ctypes.POINTER(wintypes.INT)],
             icon_buf, 2048, ctypes.byref(icon_idx))  # GetIconLocation
        return {"target": target_buf.value, "arguments": args_buf.value,
                "icon": icon_buf.value, "icon_index": icon_idx.value}
    finally:
        call(link.value, 2, wintypes.ULONG, [])
        ole32.CoUninitialize()


def main():
    ap = argparse.ArgumentParser(description="Create a Windows desktop shortcut via COM")
    ap.add_argument("--name", required=True, help="Shortcut filename without .lnk")
    ap.add_argument("--target", required=True, help="Target executable path")
    ap.add_argument("--args", default="", help="Command-line arguments")
    ap.add_argument("--icon", default=None, help="Icon path, optionally path,index")
    ap.add_argument("--workdir", default=None, help="Working directory")
    ap.add_argument("--desc", default="", help="Description / comment")
    ap.add_argument("--desktop", default=None,
                    help="Desktop directory (default: resolved via SHGetFolderPath)")
    ap.add_argument("--verify", action="store_true", help="Read back and print the shortcut")
    a = ap.parse_args()

    desktop = a.desktop or default_desktop()
    lnk = os.path.join(desktop, a.name if a.name.lower().endswith(".lnk") else a.name + ".lnk")
    create_shortcut(lnk, a.target, a.args, a.icon, a.workdir, a.desc)
    print("created:", lnk)
    if a.verify:
        for k, v in read_shortcut(lnk).items():
            print("  %-10s %s" % (k + ":", v))


if __name__ == "__main__":
    main()
