import re

# ISO 14229 negative "response pending" frame (7F <service> 78) an ECU emits while busy.
PENDING = re.compile(r"7[Ff]\s+[0-9A-Fa-f]{2}\s+78")


def decode_report(lines, pid, width):
    # ELM CAN auto-formatting prefixes long responses with length and row numbers.
    lines = [line for line in lines if not PENDING.fullmatch(line)]
    length = None
    if lines and re.fullmatch("[0-9A-Fa-f]{3}", lines[0]):
        length = int(lines[0], 16)
        lines = lines[1:]
    chunks = []
    for i, line in enumerate(lines):
        if length is not None:
            # The ELM/STN CAN row counter is a single hex nibble that wraps F -> 0.
            if not line.startswith(f"{i & 0xF:X}:"):
                raise ValueError("Missing or unordered OBD response row")
            line = line.split(":", 1)[1]
        chunks.append(bytes.fromhex(line))
    data = b"".join(chunks)
    if length is not None:
        # The adapter reports the true ISO-TP length but may print trailing frame padding.
        if len(data) < length:
            raise ValueError("Incomplete OBD response")
        data = data[:length]
    if len(data) < 3 or data[:2] != bytes([0x49, pid]) or not data[2] or len(data) != 3 + width * data[2]:
        raise ValueError(f"Unexpected Mode 09 response for PID {pid:02X}")
    return [data[i:i + width] for i in range(3, len(data), width)]
