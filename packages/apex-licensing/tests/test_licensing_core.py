"""Unit tests for Apex OS Licensing Core (Keys, Fingerprinting, Ed25519 Crypto)."""

import os
import sys

# Ensure packages/apex-licensing is on sys.path
BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if BASE_DIR not in sys.path:
    sys.path.insert(0, BASE_DIR)

from core.keys import generate_key, verify_key_format, VALID_TIERS, normalize_input
from core.fingerprint import get_machine_fingerprint, create_offline_challenge
from core.crypto import (
    generate_keypair,
    public_key_from_private,
    sign,
    verify,
    sign_license_payload,
    verify_license_token,
)


def test_key_generation_and_validation():
    print("[TEST] Testing key generation and checksum validation...")
    for tier in ["PRO", "CREATOR", "ENTERPRISE", "COMMUNITY", "OEM"]:
        key = generate_key(tier)
        assert key.startswith(f"APEX-{tier}-"), f"Key prefix mismatch: {key}"
        valid, msg, info = verify_key_format(key)
        assert valid, f"Generated key failed validation: {key} ({msg})"
        assert info["tier"] == VALID_TIERS[tier]
    print("  [OK] Valid keys for all tiers generated and verified successfully.")


def test_invalid_keys():
    print("[TEST] Testing detection of invalid/tampered keys...")
    # Bad checksum
    invalid_key = "APEX-PRO-8F2A-94B1-ZZZ"
    valid, msg, _ = verify_key_format(invalid_key)
    assert not valid, "Failed to reject invalid checksum"

    # Bad prefix
    invalid_key2 = "FEDORA-PRO-8F2A-94B1-123"
    valid2, msg2, _ = verify_key_format(invalid_key2)
    assert not valid2, "Failed to reject invalid prefix"

    # Lookalike normalization in serial chunks: 1->I/L, 0->O
    key = generate_key("PRO")
    parts = key.split("-")
    tampered_c1 = parts[2].replace("1", "I").replace("0", "O")
    tampered_key = f"{parts[0]}-{parts[1]}-{tampered_c1}-{parts[3]}-{parts[4]}"
    valid3, _, _ = verify_key_format(tampered_key)
    assert valid3, "Failed to normalize lookalikes in serial chunk (I->1, O->0)"
    print("  [OK] Invalid and normalized keys handled accurately.")


def test_hardware_fingerprint():
    print("[TEST] Testing hardware fingerprinting...")
    hwid = get_machine_fingerprint()
    assert hwid.startswith("hw_"), f"Malformed hwid: {hwid}"
    assert len(hwid) == 19, f"Unexpected hwid length: {hwid}"

    # Stable on repeated calls
    hwid2 = get_machine_fingerprint()
    assert hwid == hwid2, "Hardware fingerprint was not deterministic across calls"
    
    challenge = create_offline_challenge("APEX-PRO-8F2A-94B1-3E7", hwid)
    assert challenge.startswith("REQ-"), f"Malformed challenge: {challenge}"
    print(f"  [OK] Hardware ID generated ({hwid}) and offline challenge created ({challenge}).")


def test_ed25519_signatures():
    print("[TEST] Testing Ed25519 digital signature generation and verification...")
    priv, pub = generate_keypair()
    derived_pub = public_key_from_private(priv)
    assert pub == derived_pub, "Derived public key mismatch"

    msg = b"Apex OS Pro License - Machine: hw_abc123"
    sig = sign(msg, priv)
    assert len(sig) == 64, f"Signature length was {len(sig)}, expected 64"

    # Verification passes with valid key
    assert verify(sig, msg, pub), "Valid signature failed verification"

    # Verification fails with tampered message
    assert not verify(sig, b"Tampered message", pub), "Tampered message verified erroneously"

    # Verification fails with wrong public key
    _, other_pub = generate_keypair()
    assert not verify(sig, msg, other_pub), "Signature verified with incorrect public key"
    print("  [OK] Ed25519 digital signatures verified successfully.")


def test_license_payload_signing():
    print("[TEST] Testing structured license payload signing & verification...")
    priv, pub = generate_keypair()
    payload = {
        "key": "APEX-PRO-8F2A-94B1-3E7",
        "hwid": "hw_99a8b7c6d5e4f3a2",
        "tier": "PRO",
        "issued_at": 1730000000,
        "features": ["kernel-pro", "codecs-full", "apex-admin-pro"],
    }
    token = sign_license_payload(payload, priv)
    assert "payload" in token and "signature" in token

    valid, msg, decoded = verify_license_token(token, pub)
    assert valid, f"License token verification failed: {msg}"
    assert decoded["tier"] == "PRO"
    assert decoded["hwid"] == payload["hwid"]

    # Tamper payload
    token["payload"]["tier"] = "ENTERPRISE"
    valid_tampered, _, _ = verify_license_token(token, pub)
    assert not valid_tampered, "Tampered token payload was erroneously verified"
    print("  [OK] Structured license token signing and tamper protection passed.")


import unittest


class TestLicensingCore(unittest.TestCase):
    def test_01_key_generation_and_validation(self):
        test_key_generation_and_validation()

    def test_02_invalid_keys(self):
        test_invalid_keys()

    def test_03_hardware_fingerprint(self):
        test_hardware_fingerprint()

    def test_04_ed25519_signatures(self):
        test_ed25519_signatures()

    def test_05_license_payload_signing(self):
        test_license_payload_signing()


if __name__ == "__main__":
    test_key_generation_and_validation()
    test_invalid_keys()
    test_hardware_fingerprint()
    test_ed25519_signatures()
    test_license_payload_signing()
    print("\nALL CORE LICENSING TESTS PASSED SUCCESSFULLY!")
