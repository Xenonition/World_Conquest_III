"""Run a program on its own invisible Windows desktop and take pictures of its window.

A Windows session can hold several desktops, and only one is on screen. A program started on
another one draws as usual but is never seen, takes no focus and gets no mouse or keyboard input.
"""
import ctypes as c
import itertools
import os
import struct
import subprocess
import zlib
from ctypes import wintypes as w

GENERIC_ALL = 0x10000000
STILL_ACTIVE = 259
PW_RENDERFULLCONTENT = 2  # also pictures windows drawn by the graphics card

user, kernel, gdi = (c.WinDLL(n, use_last_error=True) for n in ("user32", "kernel32", "gdi32"))
EnumProc = c.WINFUNCTYPE(w.BOOL, w.HWND, w.LPARAM)


class StartupInfo(c.Structure):
    _fields_ = ([("cb", w.DWORD), ("reserved", w.LPWSTR), ("desktop", w.LPWSTR), ("title", w.LPWSTR)]
                + [(n, w.DWORD) for n in ("x", "y", "xs", "ys", "xc", "yc", "fill", "flags")]
                + [("show", w.WORD), ("cb2", w.WORD), ("reserved2", c.c_void_p),
                   ("stdin", w.HANDLE), ("stdout", w.HANDLE), ("stderr", w.HANDLE)])


class ProcessInfo(c.Structure):
    _fields_ = [("process", w.HANDLE), ("thread", w.HANDLE), ("pid", w.DWORD), ("tid", w.DWORD)]


def declare(lib, name, result, *args):
    fn = getattr(lib, name)
    fn.restype, fn.argtypes = result, args


declare(user, "CreateDesktopW", w.HANDLE, w.LPCWSTR, w.LPCWSTR, c.c_void_p, w.DWORD, w.DWORD, c.c_void_p)
declare(user, "CloseDesktop", w.BOOL, w.HANDLE)
declare(user, "GetThreadDesktop", w.HANDLE, w.DWORD)
declare(user, "SetThreadDesktop", w.BOOL, w.HANDLE)
declare(user, "EnumDesktopWindows", w.BOOL, w.HANDLE, EnumProc, w.LPARAM)
declare(user, "GetWindowThreadProcessId", w.DWORD, w.HWND, c.POINTER(w.DWORD))
declare(user, "GetWindowRect", w.BOOL, w.HWND, c.POINTER(w.RECT))
declare(user, "IsWindowVisible", w.BOOL, w.HWND)
declare(user, "PrintWindow", w.BOOL, w.HWND, w.HDC, w.UINT)
declare(user, "GetDC", w.HDC, w.HWND)
declare(user, "ReleaseDC", c.c_int, w.HWND, w.HDC)
declare(gdi, "CreateCompatibleDC", w.HDC, w.HDC)
declare(gdi, "CreateCompatibleBitmap", w.HBITMAP, w.HDC, c.c_int, c.c_int)
declare(gdi, "SelectObject", w.HGDIOBJ, w.HDC, w.HGDIOBJ)
declare(gdi, "GetDIBits", c.c_int, w.HDC, w.HBITMAP, w.UINT, w.UINT, c.c_void_p, c.c_void_p, w.UINT)
declare(gdi, "DeleteObject", w.BOOL, w.HGDIOBJ)
declare(gdi, "DeleteDC", w.BOOL, w.HDC)
declare(kernel, "GetExitCodeProcess", w.BOOL, w.HANDLE, c.POINTER(w.DWORD))
declare(kernel, "TerminateProcess", w.BOOL, w.HANDLE, w.UINT)
declare(kernel, "WaitForSingleObject", w.DWORD, w.HANDLE, w.DWORD)
declare(kernel, "CloseHandle", w.BOOL, w.HANDLE)
declare(kernel, "GetCurrentThreadId", w.DWORD)


def write_png(path, width, height, bgrx):
    rgb = bytearray(width * height * 3)
    rgb[0::3], rgb[1::3], rgb[2::3] = bgrx[2::4], bgrx[1::4], bgrx[0::4]
    line = width * 3
    raw = b"".join(b"\0" + rgb[y * line:(y + 1) * line] for y in range(height))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))


class HiddenProcess:
    """with HiddenProcess([exe, arg, ...]) as p: p.screenshot("x.png"). Leaving the block kills it."""

    counter = itertools.count()  # one desktop each: a program can run several

    def __init__(self, command):
        user.SetProcessDPIAware()
        name = "wc3_hidden_%d_%d" % (os.getpid(), next(self.counter))
        self.desktop = user.CreateDesktopW(name, None, None, 0, GENERIC_ALL, None)
        if not self.desktop:
            raise c.WinError(c.get_last_error())
        startup = StartupInfo(cb=c.sizeof(StartupInfo), desktop="winsta0\\" + name)
        self.info = ProcessInfo()
        line = c.create_unicode_buffer(subprocess.list2cmdline(command))
        if not kernel.CreateProcessW(None, line, None, None, False, 0, None, None, c.byref(startup), c.byref(self.info)):
            error = c.WinError(c.get_last_error())
            user.CloseDesktop(self.desktop)
            raise error

    def __enter__(self):
        return self

    def __exit__(self, *_exc):
        if self.exit_code() is None:
            kernel.TerminateProcess(self.info.process, 0)
            kernel.WaitForSingleObject(self.info.process, 5000)
        kernel.CloseHandle(self.info.thread)
        kernel.CloseHandle(self.info.process)
        user.CloseDesktop(self.desktop)

    def exit_code(self):
        """None while it runs."""
        code = w.DWORD()
        kernel.GetExitCodeProcess(self.info.process, c.byref(code))
        return None if code.value == STILL_ACTIVE else code.value

    def _window(self):
        """The program's largest visible window: (handle, width, height)."""
        found = []

        def add(hwnd, _param):
            pid, r = w.DWORD(), w.RECT()
            user.GetWindowThreadProcessId(hwnd, c.byref(pid))
            if pid.value == self.info.pid and user.IsWindowVisible(hwnd):
                user.GetWindowRect(hwnd, c.byref(r))
                found.append((hwnd, r.right - r.left, r.bottom - r.top))
            return True
        user.EnumDesktopWindows(self.desktop, EnumProc(add), 0)
        if not found:
            raise RuntimeError("the program has no window yet; wait longer")
        return max(found, key=lambda f: f[1] * f[2])

    def screenshot(self, path):
        # only a thread on the same desktop can picture its windows
        before = user.GetThreadDesktop(kernel.GetCurrentThreadId())
        if not user.SetThreadDesktop(self.desktop):
            raise c.WinError(c.get_last_error())
        try:
            hwnd, width, height = self._window()
            screen = user.GetDC(None)
            dc = gdi.CreateCompatibleDC(screen)
            bitmap = gdi.CreateCompatibleBitmap(screen, width, height)
            old = gdi.SelectObject(dc, bitmap)
            printed = user.PrintWindow(hwnd, dc, PW_RENDERFULLCONTENT)
            gdi.SelectObject(dc, old)
            header = struct.pack("IiiHHIIiiII", 40, width, -height, 1, 32, 0, 0, 0, 0, 0, 0)
            pixels = c.create_string_buffer(width * height * 4)
            gdi.GetDIBits(dc, bitmap, 0, height, pixels, header, 0)
            gdi.DeleteObject(bitmap)
            gdi.DeleteDC(dc)
            user.ReleaseDC(None, screen)
        finally:
            user.SetThreadDesktop(before)
        if not printed or not any(pixels.raw):
            raise RuntimeError("the picture came out empty; wait longer")
        write_png(path, width, height, pixels.raw)
