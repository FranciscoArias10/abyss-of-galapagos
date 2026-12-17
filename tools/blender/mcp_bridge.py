"""Local bridge for the Blender MCP server (the "Blender" Claude extension by Blender Lab).

    blender --python tools/blender/mcp_bridge.py

The MCP server sends Python code to a running Blender over a socket on
localhost:9876; normally the Blender Lab "MCP" add-on (lab.blender.org
extensions repository) listens there. This script speaks the same protocol,
so the interactive MCP tools (execute_blender_code, get_objects_summary,
render/screenshot tools...) work without installing that add-on:

  request:  {"type": "execute", "code": str, "strict_json": bool} + NUL
  reply:    {"status": "ok", "result": dict, "stdout": str, "stderr": str} + NUL
            {"status": "error", "message": str} + NUL

The code runs on Blender's main thread (from a timer) with a window context.
When it leaves a callable named `check_is_finished` (renders and other jobs
started with INVOKE_DEFAULT), that callable is polled until it returns a dict,
which becomes the reply's result.

Only 127.0.0.1 is listened on, and only while this Blender window is open:
any program on this computer can run Python in it meanwhile, exactly as with
the official add-on. BLENDER_MCP_PORT changes the port.
"""
import contextlib
import io
import json
import os
import socket
import traceback

import bpy

HOST = "127.0.0.1"
PORT = int(os.environ.get("BLENDER_MCP_PORT", "9876"))

_server = None
_pending = []   # deferred jobs: [conn, checker, strict, stdout, stderr]


def _reply(conn, payload, strict):
    try:
        data = json.dumps(payload) if strict else json.dumps(payload, default=repr)
    except (TypeError, ValueError) as ex:
        data = json.dumps({"status": "error", "message": "Result is not JSON serialisable: %s" % ex})
    try:
        conn.sendall(data.encode("utf-8") + b"\0")
    except OSError:
        pass
    finally:
        conn.close()


def _read_request(conn):
    conn.settimeout(10.0)
    buf = bytearray()
    while b"\0" not in buf:
        chunk = conn.recv(65536)
        if not chunk:
            break
        buf.extend(chunk)
    return json.loads(bytes(buf).split(b"\0", 1)[0].decode("utf-8"))


def _context_override():
    """Window (and 3D view, when there is one) for operators run from a timer."""
    wm = bpy.context.window_manager
    if not wm or not wm.windows:
        return contextlib.nullcontext()
    win = wm.windows[0]
    kw = {"window": win, "screen": win.screen}
    for area in win.screen.areas:
        if area.type == "VIEW_3D":
            region = next((r for r in area.regions if r.type == "WINDOW"), None)
            kw["area"] = area
            if region:
                kw["region"] = region
            break
    return bpy.context.temp_override(**kw)


def _execute(conn):
    try:
        req = _read_request(conn)
    except (OSError, ValueError) as ex:
        _reply(conn, {"status": "error", "message": "Bad request: %s" % ex}, True)
        return
    strict = bool(req.get("strict_json", False))
    if req.get("type") != "execute":
        _reply(conn, {"status": "error", "message": "Unknown request type %r" % req.get("type")}, True)
        return
    ns = {"__name__": "__blmcp__", "result": {}}
    out, err = io.StringIO(), io.StringIO()
    try:
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err), _context_override():
            exec(compile(req.get("code", ""), "<mcp>", "exec"), ns)
    except BaseException:   # SystemExit etc. too: the bridge must keep serving
        _reply(conn, {"status": "error", "message": traceback.format_exc(),
                      "stdout": out.getvalue(), "stderr": err.getvalue()}, True)
        return
    checker = ns.get("check_is_finished")
    if callable(checker):
        _pending.append([conn, checker, strict, out.getvalue(), err.getvalue()])
        return
    result = ns.get("result", {})
    if not isinstance(result, dict):
        _reply(conn, {"status": "error", "message": "The `result` variable must be a dict, not %s. "
                      "Wrap your return value: `result = {\"key\": value}`" % type(result).__name__}, True)
        return
    _reply(conn, {"status": "ok", "result": result, "stdout": out.getvalue(), "stderr": err.getvalue()}, strict)


def _poll():
    if _server is None:
        return None
    try:
        return _serve()
    except BaseException:
        # never let an error unregister the timer (Blender drops timers that raise)
        traceback.print_exc()
        return 0.1


def _serve():
    for job in list(_pending):
        conn, checker, strict, out, err = job
        try:
            with _context_override():
                done = checker()
        except BaseException:
            _pending.remove(job)
            _reply(conn, {"status": "error", "message": traceback.format_exc()}, True)
            continue
        if done is not None:
            _pending.remove(job)
            _reply(conn, {"status": "ok", "result": done, "stdout": out, "stderr": err}, strict)
    busy = False
    while True:
        try:
            conn, _addr = _server.accept()
        except (BlockingIOError, InterruptedError):
            break
        except OSError:
            break
        busy = True
        _execute(conn)
    return 0.02 if (busy or _pending) else 0.1


def start():
    global _server
    if _server is not None:
        return
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    try:
        s.bind((HOST, PORT))
    except OSError as ex:
        s.close()
        print("[mcp_bridge] port %d is busy (%s): is the MCP add-on or another bridge running?" % (PORT, ex))
        return
    s.listen(4)
    s.setblocking(False)
    _server = s
    bpy.app.timers.register(_poll, first_interval=0.2, persistent=True)
    print("[mcp_bridge] listening on %s:%d" % (HOST, PORT))


start()
