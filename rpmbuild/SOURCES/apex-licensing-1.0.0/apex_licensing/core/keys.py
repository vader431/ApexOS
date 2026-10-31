"""Apex OS Product Key Generation & Verification.

Format:
  APEX-<TIER>-<CHUNK1>-<CHUNK2>-<CHECKSUM>

Examples:
  APEX-PRO-8F2A-94B1-3E7
  APEX-CREATOR-M5KV-7X9P-A2C
  APEX-ENT-4H7W-2J6R-9N8
"""

import hashlib
import os
import re
from typing import Optional, Tuple, Dict, Any

# Crockford Base32 alphabet (avoids I, L, O, U to prevent reading ambiguity)
ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
ALPHABET_MAP = {c: i for i, c in enumerate(ALPHABET)}

VALID_TIERS = {
    "COMMUNITY": "COMMUNITY",
    "PRO": "PRO",
    "CREATOR": "CREATOR",
    "ENT": "ENTERPRISE",
    "ENTERPRISE": "ENTERPRISE",
    "OEM": "OEM",
}


def normalize_input(raw: str) -> str:
    """Normalize user-typed key: uppercase, strip whitespace, normalize lookalikes in alphanumeric blocks."""
    s = raw.strip().upper()
    parts = s.split("-")
    if len(parts) == 5:
        prefix, tier, c1, c2, chk = parts
        # Normalize lookalikes in serial blocks and checksum only (I/L -> 1, O -> 0)
        c1 = c1.replace("I", "1").replace("L", "1").replace("O", "0")
        c2 = c2.replace("I", "1").replace("L", "1").replace("O", "0")
        chk = chk.replace("I", "1").replace("L", "1").replace("O", "0")
        return f"{prefix}-{tier}-{c1}-{c2}-{chk}"
    return s


def compute_checksum(tier: str, serial: str) -> str:
    """Compute a 3-character Crockford Base32 checksum over the tier and serial payload."""
    payload = f"APEX:{tier}:{serial}".encode("utf-8")
    digest = hashlib.sha256(payload).digest()
    # Take 15 bits (3 x 5 bits) for a 3-character base32 checksum (32,768 states)
    val = (digest[0] << 16) | (digest[1] << 8) | digest[2]
    c1 = ALPHABET[(val >> 10) & 0x1F]
    c2 = ALPHABET[(val >> 5) & 0x1F]
    c3 = ALPHABET[val & 0x1F]
    return f"{c1}{c2}{c3}"


def generate_key(tier: str = "PRO") -> str:
    """Generate a valid, formatted Apex OS product key."""
    tier_upper = tier.upper()
    if tier_upper not in VALID_TIERS:
        raise ValueError(f"Unknown tier: {tier}. Must be one of {list(VALID_TIERS.keys())}")
    
    # Generate 8 random Base32 characters for serial (40 bits entropy)
    rand_bytes = os.urandom(8)
    serial_chars = [ALPHABET[b % 32] for b in rand_bytes]
    chunk1 = "".join(serial_chars[0:4])
    chunk2 = "".join(serial_chars[4:8])
    serial = f"{chunk1}{chunk2}"

    checksum = compute_checksum(tier_upper, serial)
    return f"APEX-{tier_upper}-{chunk1}-{chunk2}-{checksum}"


def verify_key_format(key_string: str) -> Tuple[bool, str, Dict[str, Any]]:
    """Validate product key syntax and checksum integrity.
    
    Returns:
        (is_valid, message, info_dict)
    """
    clean = normalize_input(key_string)
    parts = clean.split("-")
    if len(parts) != 5:
        return False, "Invalid key structure. Expected: APEX-<TIER>-<XXXX>-<XXXX>-<XXX>", {}

    prefix, tier_part, chunk1, chunk2, checksum = parts
    if prefix != "APEX":
        return False, f"Invalid prefix '{prefix}'. Must start with APEX", {}

    if tier_part not in VALID_TIERS:
        return False, f"Unknown edition '{tier_part}'", {}

    tier_canonical = VALID_TIERS[tier_part]
    serial = f"{chunk1}{chunk2}"

    if len(chunk1) != 4 or len(chunk2) != 4 or len(checksum) != 3:
        return False, "Invalid block length in product key", {}

    # Check all characters against Base32 alphabet
    for c in serial + checksum:
        if c not in ALPHABET_MAP:
            return False, f"Invalid character '{c}' in product key", {}

    expected_checksum = compute_checksum(tier_part, serial)
    if checksum != expected_checksum:
        return False, "Key checksum verification failed. Please check for typos.", {}

    return True, "Key format and checksum are valid", {
        "key": f"APEX-{tier_part}-{chunk1}-{chunk2}-{checksum}",
        "tier": tier_canonical,
        "serial": serial,
    }
