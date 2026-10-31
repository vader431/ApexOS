"""Apex OS Ed25519 Cryptographic Signing & Verification Engine.

Provides RFC 8032 Edwards-curve Ed25519 digital signatures.
Features a self-contained, pure-Python implementation requiring zero external
C/binary dependencies, guaranteeing 100% portability across all minimal live
environments, installers, and server containers.
"""

import hashlib
import json
import os
from typing import Tuple, Dict, Any, Union

# --- RFC 8032 / Edwards25519 Curve Parameters ---
Q = 2**255 - 19
L = 2**252 + 27742317777372353535851937790883648493
D = -121665 * pow(121666, Q - 2, Q) % Q
I = pow(2, (Q - 1) // 4, Q)
BY = 4 * pow(5, Q - 2, Q) % Q
BX = 0

# Recover base point BX
def _recover_x(y: int, sign: int) -> int:
    if y >= Q:
        return -1
    x2 = (y * y - 1) * pow(D * y * y + 1, Q - 2, Q) % Q
    if x2 == 0:
        return 0 if sign == 0 else -1
    x = pow(x2, (Q + 3) // 8, Q)
    if (x * x - x2) % Q != 0:
        x = (x * I) % Q
    if (x * x - x2) % Q != 0:
        return -1
    if (x & 1) != sign:
        x = Q - x
    return x

BX = _recover_x(BY, 0)
B = (BX, BY, 1, (BX * BY) % Q)


def _edwards_add(p: Tuple[int, int, int, int], q: Tuple[int, int, int, int]) -> Tuple[int, int, int, int]:
    (x1, y1, z1, t1) = p
    (x2, y2, z2, t2) = q
    a = (y1 - x1) * (y2 - x2) % Q
    b = (y1 + x1) * (y2 + x2) % Q
    c = 2 * t1 * t2 * D % Q
    d = 2 * z1 * z2 % Q
    e = (b - a) % Q
    f = (d - c) % Q
    g = (d + c) % Q
    h = (b + a) % Q
    return ((e * f) % Q, (g * h) % Q, (f * g) % Q, (e * h) % Q)


def _scalarmult(pt: Tuple[int, int, int, int], n: int) -> Tuple[int, int, int, int]:
    res = (0, 1, 1, 0)
    cur = pt
    while n > 0:
        if n & 1:
            res = _edwards_add(res, cur)
        cur = _edwards_add(cur, cur)
        n >>= 1
    return res


def _encode_point(pt: Tuple[int, int, int, int]) -> bytes:
    (x, y, z, _) = pt
    zi = pow(z, Q - 2, Q)
    xr = (x * zi) % Q
    yr = (y * zi) % Q
    return int.to_bytes(yr | ((xr & 1) << 255), 32, "little")


def _decode_point(b: bytes) -> Union[Tuple[int, int, int, int], None]:
    if len(b) != 32:
        return None
    val = int.from_bytes(b, "little")
    sign = (val >> 255) & 1
    y = val & ((1 << 255) - 1)
    x = _recover_x(y, sign)
    if x < 0:
        return None
    return (x, y, 1, (x * y) % Q)


# --- Ed25519 API ---

def generate_keypair() -> Tuple[bytes, bytes]:
    """Generate a new Ed25519 private seed (32 bytes) and public key (32 bytes)."""
    seed = os.urandom(32)
    h = hashlib.sha512(seed).digest()
    a = int.from_bytes(h[:32], "little")
    a &= (1 << 254) - 8
    a |= (1 << 254)
    pub_point = _scalarmult(B, a)
    public_key = _encode_point(pub_point)
    return seed, public_key


def public_key_from_private(seed: bytes) -> bytes:
    """Derive 32-byte public key from 32-byte private seed."""
    h = hashlib.sha512(seed).digest()
    a = int.from_bytes(h[:32], "little")
    a &= (1 << 254) - 8
    a |= (1 << 254)
    pub_point = _scalarmult(B, a)
    return _encode_point(pub_point)


def sign(message: bytes, seed: bytes) -> bytes:
    """Sign an arbitrary message using Ed25519 private seed. Returns 64-byte signature."""
    h = hashlib.sha512(seed).digest()
    a = int.from_bytes(h[:32], "little")
    a &= (1 << 254) - 8
    a |= (1 << 254)
    
    prefix = h[32:]
    r_hash = hashlib.sha512(prefix + message).digest()
    r = int.from_bytes(r_hash, "little") % L
    
    r_pt = _scalarmult(B, r)
    r_bytes = _encode_point(r_pt)
    
    public_key = _encode_point(_scalarmult(B, a))
    
    k_hash = hashlib.sha512(r_bytes + public_key + message).digest()
    k = int.from_bytes(k_hash, "little") % L
    
    s = (r + k * a) % L
    return r_bytes + int.to_bytes(s, 32, "little")


def verify(signature: bytes, message: bytes, public_key: bytes) -> bool:
    """Verify an Ed25519 64-byte signature against public key and message."""
    if len(signature) != 64 or len(public_key) != 32:
        return False
    
    r_bytes = signature[:32]
    s = int.from_bytes(signature[32:], "little")
    if s >= L:
        return False
    
    a_pt = _decode_point(public_key)
    if a_pt is None:
        return False
    
    k_hash = hashlib.sha512(r_bytes + public_key + message).digest()
    k = int.from_bytes(k_hash, "little") % L
    
    # Check [s]B == R + [k]A
    sb = _scalarmult(B, s)
    ka = _scalarmult(a_pt, k)
    
    r_pt = _decode_point(r_bytes)
    if r_pt is None:
        return False
    
    rhs = _edwards_add(r_pt, ka)
    return _encode_point(sb) == _encode_point(rhs)


# --- License Payload Signing Helpers ---

def sign_license_payload(payload: Dict[str, Any], private_seed: bytes) -> Dict[str, Any]:
    """Serialize payload to deterministic canonical JSON and attach Ed25519 signature."""
    canonical = json.dumps(payload, sort_keys=True, separators=(",", ":")).encode("utf-8")
    sig = sign(canonical, private_seed)
    return {
        "payload": payload,
        "signature": sig.hex(),
    }


def verify_license_token(token: Dict[str, Any], public_key: bytes) -> Tuple[bool, str, Dict[str, Any]]:
    """Verify digital signature on a license token."""
    if "payload" not in token or "signature" not in token:
        return False, "Malformed license token format", {}
    
    try:
        sig_bytes = bytes.fromhex(token["signature"])
    except ValueError:
        return False, "Invalid signature hex format", {}
        
    canonical = json.dumps(token["payload"], sort_keys=True, separators=(",", ":")).encode("utf-8")
    if not verify(sig_bytes, canonical, public_key):
        return False, "Cryptographic signature verification failed", {}
        
    return True, "License token signature is authentic and valid", token["payload"]

