"""Minimal RFC 6455 WebSocket + MQTT 3.1.1 broker for automated RelayFlow tests."""
import asyncio
import base64
import hashlib
import struct
import sys

WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
SUBSCRIBERS: dict[str, set[asyncio.StreamWriter]] = {}


def ws_frame(payload: bytes, opcode: int = 0x2) -> bytes:
    header = bytearray([0x80 | opcode])
    n = len(payload)
    if n < 126:
        header.append(n)
    elif n < 65536:
        header.append(126)
        header.extend(struct.pack("!H", n))
    else:
        header.append(127)
        header.extend(struct.pack("!Q", n))
    return bytes(header) + payload


async def read_ws_frame(reader: asyncio.StreamReader):
    hdr = await reader.readexactly(2)
    opcode = hdr[0] & 0x0F
    masked = (hdr[1] & 0x80) != 0
    length = hdr[1] & 0x7F
    if length == 126:
        length = struct.unpack("!H", await reader.readexactly(2))[0]
    elif length == 127:
        length = struct.unpack("!Q", await reader.readexactly(8))[0]
    mask = await reader.readexactly(4) if masked else b""
    data = bytearray(await reader.readexactly(length))
    if masked:
        for i in range(length):
            data[i] ^= mask[i & 3]
    return opcode, bytes(data)


def encode_varint(n: int) -> bytes:
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        if n:
            b |= 0x80
        out.append(b)
        if not n:
            break
    return bytes(out)


def build_publish(topic: str, payload: bytes) -> bytes:
    tb = topic.encode("utf-8")
    body = struct.pack("!H", len(tb)) + tb + payload
    return b"\x30" + encode_varint(len(body)) + body


def parse_mqtt_packets(buf: bytearray):
    packets = []
    offset = 0
    total = len(buf)
    while offset + 2 <= total:
        hdr = buf[offset]
        ptype = (hdr >> 4) & 0x0F
        flags = hdr & 0x0F
        pos = offset + 1
        mult = 1
        rem = 0
        done = False
        for _ in range(4):
            if pos >= total:
                break
            b = buf[pos]
            pos += 1
            rem += (b & 0x7F) * mult
            if (b & 0x80) == 0:
                done = True
                break
            mult *= 128
        if not done or pos + rem > total:
            break
        packets.append((ptype, flags, bytes(buf[pos:pos + rem])))
        offset = pos + rem
    if offset:
        del buf[:offset]
    return packets


async def handle_client(reader: asyncio.StreamReader, writer: asyncio.StreamWriter):
    my_topics: set[str] = set()
    try:
        raw_req = await asyncio.wait_for(reader.readuntil(b"\r\n\r\n"), timeout=5.0)
        headers = {}
        for line in raw_req.decode("latin1").split("\r\n")[1:]:
            if ":" in line:
                k, v = line.split(":", 1)
                headers[k.strip().lower()] = v.strip()
        key = headers.get("sec-websocket-key", "")
        accept = base64.b64encode(hashlib.sha1((key + WS_GUID).encode("ascii")).digest()).decode("ascii")
        proto = "Sec-WebSocket-Protocol: mqtt\r\n" if "mqtt" in headers.get("sec-websocket-protocol", "").lower() else ""
        resp = (
            "HTTP/1.1 101 Switching Protocols\r\n"
            "Upgrade: websocket\r\n"
            "Connection: Upgrade\r\n"
            f"Sec-WebSocket-Accept: {accept}\r\n"
            f"{proto}\r\n"
        )
        writer.write(resp.encode("ascii"))
        await writer.drain()

        rx = bytearray()
        while True:
            opcode, data = await read_ws_frame(reader)
            if opcode == 0x8:  # CLOSE
                break
            if opcode == 0x9:  # PING
                writer.write(ws_frame(data, 0xA))
                await writer.drain()
                continue
            if opcode != 0x2:
                continue
            rx.extend(data)
            for ptype, flags, body in parse_mqtt_packets(rx):
                if ptype == 1:  # CONNECT
                    writer.write(ws_frame(b"\x20\x02\x00\x00"))
                    await writer.drain()
                elif ptype == 8:  # SUBSCRIBE
                    pid = body[:2]
                    tlen = struct.unpack("!H", body[2:4])[0]
                    topic = body[4:4 + tlen].decode("utf-8")
                    SUBSCRIBERS.setdefault(topic, set()).add(writer)
                    my_topics.add(topic)
                    writer.write(ws_frame(b"\x90\x03" + pid + b"\x00"))
                    await writer.drain()
                elif ptype == 3:  # PUBLISH
                    tlen = struct.unpack("!H", body[:2])[0]
                    topic = body[2:2 + tlen].decode("utf-8")
                    pstart = 2 + tlen + (2 if ((flags >> 1) & 0x3) > 0 else 0)
                    payload = body[pstart:]
                    pkt = ws_frame(build_publish(topic, payload))
                    for sub in list(SUBSCRIBERS.get(topic, ())):
                        if not sub.is_closing():
                            sub.write(pkt)
                            try:
                                await sub.drain()
                            except OSError:
                                pass
                elif ptype == 12:  # PINGREQ
                    writer.write(ws_frame(b"\xD0\x00"))
                    await writer.drain()
                elif ptype == 14:  # DISCONNECT
                    return
    except (asyncio.IncompleteReadError, asyncio.TimeoutError, ConnectionError, OSError):
        pass
    finally:
        for topic in my_topics:
            subs = SUBSCRIBERS.get(topic)
            if subs:
                subs.discard(writer)
                if not subs:
                    SUBSCRIBERS.pop(topic, None)
        try:
            writer.close()
            await writer.wait_closed()
        except OSError:
            pass


async def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 18884
    server = await asyncio.start_server(handle_client, "127.0.0.1", port)
    print(f"MOCK_MQTT_WS_READY ws://127.0.0.1:{port}/mqtt", flush=True)
    async with server:
        await server.serve_forever()


if __name__ == "__main__":
    asyncio.run(main())
