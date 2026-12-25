#!/usr/bin/env python3
"""
Packs all chapters, dictionary, and gallery JSON from app/assets/data/
into compressed + encrypted binary blobs under app/assets/pak/*.dat
so no plaintext story JSON ships inside the compiled APK/IPA.
"""

from __future__ import annotations

import json
import secrets
import struct
import zlib
from pathlib import Path

APP_DIR = Path(__file__).resolve().parent.parent  # d:\DESKTOP\yishijie\app
SRC_DATA = APP_DIR / "assets" / "data"
PAK_DIR = APP_DIR / "assets" / "pak"

# Must mirror lib/services/asset_cipher.dart
_K_PART_A = [0x4D, 0x69, 0x6B, 0x6F, 0x2D, 0x59, 0x53, 0x4A]
_K_PART_B = [0x32, 0x30, 0x32, 0x36, 0x23, 0x44, 0x65, 0x6D]
_K_MASK = 0x5A
_MAGIC = b"YSC1"


def _derive_base_key() -> bytes:
    out = bytearray(16)
    for i in range(8):
        out[i] = (_K_PART_A[i] ^ _K_MASK ^ (i * 17)) & 0xFF
        out[i + 8] = (_K_PART_B[i] ^ (_K_MASK ^ 0x3C) ^ ((i + 8) * 31)) & 0xFF
    return bytes(out)


def _mix32(x: int) -> int:
    x &= 0xFFFFFFFF
    x ^= (x >> 16)
    x = (x * 0x7FEB352D) & 0xFFFFFFFF
    x ^= (x >> 15)
    x = (x * 0x846CA68B) & 0xFFFFFFFF
    x ^= (x >> 16)
    return x


def _keystream(base_key: bytes, salt: bytes, length: int) -> bytes:
    s0 = struct.unpack(">I", base_key[0:4])[0] ^ struct.unpack(">I", salt[0:4])[0]
    s1 = struct.unpack(">I", base_key[4:8])[0] ^ struct.unpack(">I", salt[4:8])[0]
    s2 = struct.unpack(">I", base_key[8:12])[0] ^ struct.unpack(">I", salt[8:12])[0]
    s3 = struct.unpack(">I", base_key[12:16])[0] ^ struct.unpack(">I", salt[12:16])[0]

    out = bytearray(length)
    pos = 0
    counter = 0
    while pos < length:
        s0 = _mix32(s0 + 0x9E3779B9 + counter)
        s1 = _mix32(s1 ^ s0 ^ 0x85EBCA6B)
        s2 = _mix32(s2 + s1 + 0xC2B2AE35)
        s3 = _mix32(s3 ^ s2 ^ counter)
        block = struct.pack(">IIII", s0 ^ s2, s1 ^ s3, (s0 + s3) & 0xFFFFFFFF, (s1 + s2) & 0xFFFFFFFF)
        take = min(16, length - pos)
        out[pos : pos + take] = block[:take]
        pos += take
        counter = (counter + 1) & 0xFFFFFFFF
    return bytes(out)


def encrypt_blob(raw_utf8: bytes) -> bytes:
    compressed = zlib.compress(raw_utf8, level=9)
    checksum = zlib.adler32(compressed) & 0xFFFFFFFF
    salt = secrets.token_bytes(16)
    ks = _keystream(_derive_base_key(), salt, len(compressed))
    cipher = bytes(a ^ b for a, b in zip(compressed, ks))
    header = _MAGIC + struct.pack(">II", len(compressed), checksum) + salt
    return header + cipher


def main() -> None:
    PAK_DIR.mkdir(parents=True, exist_ok=True)
    for old in PAK_DIR.glob("*.dat"):
        old.unlink()

    manifest_full = json.loads((SRC_DATA / "manifest.json").read_text(encoding="utf-8"))
    packed_chapters = []
    blobs: dict[str, bytes] = {}

    for idx, ch in enumerate(manifest_full["chapters"]):
        pak_name = f"b{idx + 4:02d}.dat"
        ch_meta = dict(ch)
        src_story_path = SRC_DATA / ch["storyFile"]
        if not src_story_path.exists():
            raise FileNotFoundError(f"Missing story file: {src_story_path}")
        story_compact = json.dumps(
            json.loads(src_story_path.read_text(encoding="utf-8")),
            ensure_ascii=False,
            separators=(",", ":"),
        ).encode("utf-8")
        blobs[pak_name] = story_compact
        ch_meta["storyFile"] = pak_name
        packed_chapters.append(ch_meta)

    packed_manifest = {
        "schemaVersion": manifest_full.get("schemaVersion", "1.0"),
        "gameTitle": "异次元通讯",
        "source": "yishijie_unified",
        "dictionaryFile": "b02.dat",
        "galleryFile": "b03.dat",
        "chapters": packed_chapters,
    }
    dict_full = json.loads((SRC_DATA / "dictionary.json").read_text(encoding="utf-8"))
    gallery_full = json.loads((SRC_DATA / "gallery.json").read_text(encoding="utf-8"))

    blobs["b01.dat"] = json.dumps(packed_manifest, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    blobs["b02.dat"] = json.dumps(dict_full, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    blobs["b03.dat"] = json.dumps(gallery_full, ensure_ascii=False, separators=(",", ":")).encode("utf-8")

    for name in sorted(blobs.keys()):
        payload = blobs[name]
        enc = encrypt_blob(payload)
        (PAK_DIR / name).write_bytes(enc)
        print(f"[PAK] {name}: plain={len(payload):,} B -> encrypted={len(enc):,} B")

    print(
        f"[DONE] Packed into {PAK_DIR}: "
        f"{len(packed_chapters)} chapters, "
        f"{len(dict_full['entries'])} dict entries, "
        f"{len(gallery_full['entries'])} gallery items."
    )


if __name__ == "__main__":
    main()
