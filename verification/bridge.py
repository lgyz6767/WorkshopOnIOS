#!/usr/bin/env python3
"""Local bridge: plain TCP  <->  wss://<cm>/cmsocket/

Swift on Linux cannot open wss:// URLs, so the verification harness dials this
plain TCP listener and the bridge relays each payload as a binary WebSocket
frame to a real Steam connection manager.
"""
import argparse
import asyncio

import websockets


async def pump_tcp_to_ws(reader, ws):
    """Swift sends length-prefixed frames; each becomes one WebSocket message."""
    try:
        while True:
            header = await reader.readexactly(4)
            length = int.from_bytes(header, "little")
            chunk = await reader.readexactly(length)
            print(f"[bridge] tcp->ws {length}B", flush=True)
            await ws.send(chunk)
    finally:
        await ws.close()


async def pump_ws_to_tcp(ws, writer):
    try:
        async for message in ws:
            print(f"[bridge] ws->tcp {len(message)}B", flush=True)
            if isinstance(message, bytes):
                writer.write(message)
            else:
                writer.write(message.encode())
            await writer.drain()
    finally:
        writer.close()


async def handle(reader, writer, target):
    url = f"wss://{target}/cmsocket/"
    try:
        async with websockets.connect(url, max_size=None, ping_interval=None) as ws:
            print(f"[bridge] connected {url}", flush=True)
            await asyncio.gather(
                pump_tcp_to_ws(reader, ws),
                pump_ws_to_tcp(ws, writer),
            )
    except Exception as exc:  # noqa: BLE001
        print(f"[bridge] error: {exc!r}", flush=True)
        writer.close()


async def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--target", required=True, help="host:port of the CM")
    parser.add_argument("--listen", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=7777)
    args = parser.parse_args()

    server = await asyncio.start_server(
        lambda r, w: handle(r, w, args.target), args.listen, args.port
    )
    print(f"[bridge] listening {args.listen}:{args.port} -> {args.target}", flush=True)
    async with server:
        await server.serve_forever()


if __name__ == "__main__":
    asyncio.run(main())
